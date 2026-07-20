###############################################################################
# terraform-aws-network-manager — variables
#
# Composite AWS Network Manager / Cloud WAN module. Keystone chain:
# aws_networkmanager_global_network.this (account-wide container)
# -> aws_networkmanager_core_network.this (singleton Cloud WAN backbone)
# -> aws_networkmanager_core_network_policy_attachment.this (conditional)
# Everything else (sites, devices, links, link associations, and the six
# *_attachment resource types) is a child collection keyed by a stable
# caller-chosen string and rendered with for_each.
#
# Cross-references to a sibling collection created by THIS module accept
# either the module-local `*_key` (looked up in main.tf) or an externally
# managed `*_id`/`*_arn` — exactly one of each pair, mirroring the
# terraform-aws-transit-gateway attachment_key / transit_gateway_attachment_id
# pattern.
###############################################################################

###############################################################################
# Identity
###############################################################################

variable "name" {
 description = <<EOT
Logical name for the Network Manager fabric. Neither the global network nor
the core network has a native `name` argument in the AWS API, so this value is
surfaced purely as the `Name` tag on both keystones (and takes precedence over
any `Name` key supplied in var.tags). Leave null to omit the Name tag entirely.
EOT
 type = string
 default = null
}

###############################################################################
# Global network (keystone 1)
###############################################################################

variable "global_network_description" {
 description = "Free-text description of the global network, shown in the console and DescribeGlobalNetworks API."
 type = string
 default = null
}

###############################################################################
# Core network (keystone 2 — singleton Cloud WAN backbone)
###############################################################################

variable "core_network_description" {
 description = "Free-text description of the core network."
 type = string
 default = null
}

variable "create_base_policy" {
 description = <<EOT
Whether to create a base policy when the core network is created, setting it
to LIVE so attachments (e.g. VPC attachments) can be created before the full
policy document in var.core_network_policy_document is attached. This solves
the chicken-and-egg problem where a real policy document has static routes
pointing at attachment ids that do not exist yet: create the core network with
create_base_policy = true (and this module's attachments), THEN apply the real
policy in a second pass via var.core_network_policy_document. AWS overrides the
base policy with the LIVE policy once aws_networkmanager_core_network_policy_
attachment.this is created. Default false — most callers supply a complete
var.core_network_policy_document from the start.
EOT
 type = bool
 default = false
}

variable "base_policy_document" {
 description = <<EOT
Full JSON base-policy document for create_base_policy, for customizing the
ASN / edge locations of the auto-generated base policy (build with the
aws_networkmanager_core_network_policy_document DATA SOURCE — out of this
module's resource scope but the recommended authoring pattern; see README).
Conflicts with base_policy_regions — set at most one. Null lets AWS build a
minimal base policy from base_policy_regions (or the provider Region).
EOT
 type = string
 default = null

 validation {
 condition = var.base_policy_document == null || var.base_policy_regions == null
 error_message = "Set at most one of base_policy_document or base_policy_regions, not both."
 }
}

variable "base_policy_regions" {
 description = <<EOT
List of Regions to seed into the auto-generated base policy's edge-locations
(used with create_base_policy = true for a multi-Region backbone without
hand-building base_policy_document). Conflicts with base_policy_document. Null
defaults the base policy to a single edge location in the provider's Region.
EOT
 type = list(string)
 default = null
}

variable "core_network_policy_document" {
 description = <<EOT
The full Cloud WAN core network policy — a large JSON document defining
segments (isolated routing domains), segment-actions (static routes /
sharing), attachment-policy rules (which segment an attachment lands in), and
core-network-configuration (ASN ranges, edge Regions). THIS IS THE SINGLE MOST
IMPORTANT AND ERROR-PRONE INPUT TO THIS MODULE.

Strongly prefer building this value with the
`aws_networkmanager_core_network_policy_document` DATA SOURCE (a well-typed
HCL structure the provider renders to JSON for you) rather than hand-writing
or interpolating a raw JSON string — the data source is intentionally NOT one
of this module's owned resources (it produces a value, not infrastructure), so
compose it in the CALLER and pass the resulting `.json` output here.

Null skips aws_networkmanager_core_network_policy_attachment entirely (the
core network exists with no LIVE policy other than the optional base policy —
useful for a first pass with create_base_policy = true). Applying a policy is
NOT instantaneous: AWS runs an asynchronous change-set across every core
network edge; see the eventual-consistency note in Architecture Notes.

SECURE-BY-DEFAULT DESIGN PRINCIPLE (enforced by convention, not by this
variable's type): design your segments with explicit isolation —
`isolate-attachments = true` and `require-attachment-acceptance = true` on
sensitive segments — rather than one flat segment where every attachment can
reach every other attachment. Deny-by-default inter-segment routing, with
narrow `share`/`when-sent-to` actions opening only the paths you intend, is
the recommended posture for a regulated-FI backbone.
EOT
 type = string
 default = null
}

###############################################################################
# Sites (child collection — for_each over map(object))
###############################################################################

variable "sites" {
 description = <<EOT
Map of Network Manager sites keyed by a stable caller-chosen label, each
rendered as one aws_networkmanager_site. A site is a physical location (a
data center, an office) that devices and links belong to. The key is
referenced elsewhere in this module as `site_key` and appears in the
site_ids output.

 - description: free-text description. (default null)
 - location.address/latitude/longitude: physical location, shown on the
 Network Manager console map. (default null / not set)
 - tags: per-site tags, merged over var.tags. (default {})

 sites = {
 hq = {
 description = "Headquarters data center"
 location = { address = "123 Main St", latitude = "47.6062", longitude = "-122.3321" }
 }
 }
EOT
 type = map(object({
 description = optional(string)
 location = optional(object({
 address = optional(string)
 latitude = optional(string)
 longitude = optional(string)
 }))
 tags = optional(map(string), {})
 }))
 default = {}
}

###############################################################################
# Devices (child collection — for_each over map(object))
###############################################################################

variable "devices" {
 description = <<EOT
Map of Network Manager devices keyed by a stable caller-chosen label, each
rendered as one aws_networkmanager_device. A device represents a physical or
virtual network appliance (router, firewall, SD-WAN edge) at a site. The key
is referenced elsewhere in this module as `device_key` and appears in the
device_ids output.

 - site_key / site_id: site this device belongs to. Set at most one (both
 null omits the site association).
 - description: free-text description. (default null)
 - model / vendor / type / serial_number: free-text device metadata. (default null)
 - aws_location.subnet_arn/zone: for a device that IS an AWS resource
 (e.g. an Outpost appliance). (default null / not set)
 - location.address/latitude/longitude: physical location override; when
 both site_id and location are set, the site's location is used for
 console visualization (AWS behavior, not enforced by this module).
 - tags: per-device tags, merged over var.tags. (default {})

 devices = {
 edge-01 = { site_key = "hq", vendor = "Cisco", model = "ISR4451", type = "router" }
 }
EOT
 type = map(object({
 site_key = optional(string)
 site_id = optional(string)
 description = optional(string)
 model = optional(string)
 vendor = optional(string)
 type = optional(string)
 serial_number = optional(string)
 aws_location = optional(object({
 subnet_arn = optional(string)
 zone = optional(string)
 }))
 location = optional(object({
 address = optional(string)
 latitude = optional(string)
 longitude = optional(string)
 }))
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.devices: !(v.site_key != null && v.site_id != null)])
 error_message = "Each devices[*] must set at most one of site_key or site_id, not both."
 }
}

###############################################################################
# Links (child collection — for_each over map(object))
###############################################################################

variable "links" {
 description = <<EOT
Map of Network Manager links keyed by a stable caller-chosen label, each
rendered as one aws_networkmanager_link. A link represents the physical/ISP
circuit at a site (its bandwidth and provider). The key is referenced
elsewhere as `link_key` and appears in the link_ids output.

 - site_key / site_id: site this link belongs to. Set exactly one.
 - bandwidth.upload_speed/download_speed: Mbps. (both optional; set what
 you know)
 - description / provider_name / type: free-text metadata. (default null)
 - tags: per-link tags, merged over var.tags. (default {})

 links = {
 isp-a = { site_key = "hq", bandwidth = { upload_speed = 100, download_speed = 500 }, provider_name = "MegaCorp" }
 }
EOT
 type = map(object({
 site_key = optional(string)
 site_id = optional(string)
 bandwidth = optional(object({
 upload_speed = optional(number)
 download_speed = optional(number)
 }), {})
 description = optional(string)
 provider_name = optional(string)
 type = optional(string)
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.links: (v.site_key != null) != (v.site_id != null)])
 error_message = "Each links[*] must set exactly one of site_key or site_id."
 }
}

###############################################################################
# Link associations (child collection — for_each over map(object))
#
# Binds a link to a device at the same site. A device can have many links; a
# link can serve many devices.
###############################################################################

variable "link_associations" {
 description = <<EOT
Map of link-to-device associations keyed by a stable caller-chosen label, each
rendered as one aws_networkmanager_link_association. Reference the device and
link either by the key of one created in THIS module or by an
externally-managed id — set exactly one of each pair. Device and link must
belong to the same site (AWS-enforced, not validated here).

 link_associations = {
 edge01-isp-a = { device_key = "edge-01", link_key = "isp-a" }
 }
EOT
 type = map(object({
 device_key = optional(string)
 device_id = optional(string)
 link_key = optional(string)
 link_id = optional(string)
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.link_associations: (v.device_key != null) != (v.device_id != null)])
 error_message = "Each link_associations[*] must set exactly one of device_key or device_id."
 }

 validation {
 condition = alltrue([for k, v in var.link_associations: (v.link_key != null) != (v.link_id != null)])
 error_message = "Each link_associations[*] must set exactly one of link_key or link_id."
 }
}

###############################################################################
# VPC attachments (child collection — for_each over map(object))
###############################################################################

variable "vpc_attachments" {
 description = <<EOT
Map of VPC attachments keyed by a stable caller-chosen label, each rendered as
one aws_networkmanager_vpc_attachment — the most common way to connect a VPC
to the Cloud WAN core network. The key is referenced in the vpc_attachment_ids
output. Requires the core network to have a LIVE policy (or create_base_policy
= true) before these can be created — see var.core_network_policy_document.

 - vpc_arn: ARN of the VPC to attach. FORCE-NEW. From terraform-aws-vpc. (required)
 - subnet_arns: one subnet ARN per AZ to make reachable. From terraform-aws-vpc. (required)
 - options.appliance_mode_support: keep flow symmetry through a stateful appliance. (default false)
 - options.dns_support: DNS resolution for this attachment. (default true)
 - options.ipv6_support: IPv6 routing for this attachment. (default false)
 - options.security_group_referencing_support: SG-reference support across the core network. (default false)
 - routing_policy_label: label applied for traffic routing decisions. FORCE-NEW. (default null)
 - tags: per-attachment tags, merged over var.tags. (default {})

 vpc_attachments = {
 app = { vpc_arn = module.app_vpc.arn, subnet_arns = values(module.app_vpc.private_subnet_arns) }
 }
EOT
 type = map(object({
 vpc_arn = string
 subnet_arns = list(string)
 options = optional(object({
 appliance_mode_support = optional(bool, false)
 dns_support = optional(bool, true)
 ipv6_support = optional(bool, false)
 security_group_referencing_support = optional(bool, false)
 }), {})
 routing_policy_label = optional(string)
 tags = optional(map(string), {})
 }))
 default = {}
}

###############################################################################
# Connect attachments (child collection — for_each over map(object))
#
# A Connect attachment is AWS's SD-WAN-style overlay: it rides on top of an
# existing VPC or Transit Gateway attachment (the "transport" attachment) and
# terminates GRE or no-encapsulation tunnels from Connect peers.
###############################################################################

variable "connect_attachments" {
 description = <<EOT
Map of Connect attachments keyed by a stable caller-chosen label, each
rendered as one aws_networkmanager_connect_attachment. The key is referenced
elsewhere as `connect_attachment_key` (in var.connect_peers) and appears in
the connect_attachment_ids output.

 - edge_location: core network edge Region to place this attachment in. (required)
 - transport_attachment_key: key in var.vpc_attachments (the underlying transport). Set this OR transport_attachment_id.
 - transport_attachment_id: external transport attachment id. Set this OR transport_attachment_key.
 - options.protocol: "GRE" or "NO_ENCAP". FORCE-NEW. (default "GRE")
 - routing_policy_label: label applied for traffic routing decisions. FORCE-NEW. (default null)
 - tags: per-attachment tags, merged over var.tags. (default {})

 connect_attachments = {
 sdwan = { edge_location = "us-east-1", transport_attachment_key = "app", options = { protocol = "GRE" } }
 }
EOT
 type = map(object({
 edge_location = string
 transport_attachment_key = optional(string)
 transport_attachment_id = optional(string)
 options = optional(object({
 protocol = optional(string, "GRE")
 }), {})
 routing_policy_label = optional(string)
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.connect_attachments: (v.transport_attachment_key != null) != (v.transport_attachment_id != null)])
 error_message = "Each connect_attachments[*] must set exactly one of transport_attachment_key or transport_attachment_id."
 }

 validation {
 condition = alltrue([for k, v in var.connect_attachments: contains(["GRE", "NO_ENCAP"], v.options.protocol)])
 error_message = "Each connect_attachments[*].options.protocol must be \"GRE\" or \"NO_ENCAP\"."
 }
}

###############################################################################
# Connect peers (child collection — for_each over map(object))
#
# A Connect peer is the BGP session established over a Connect attachment
# (typically to an on-prem SD-WAN device or appliance).
###############################################################################

variable "connect_peers" {
 description = <<EOT
Map of Connect peers keyed by a stable caller-chosen label, each rendered as
one aws_networkmanager_connect_peer. The key appears in the
connect_peer_ids output.

 - connect_attachment_key: key in var.connect_attachments. Set this OR connect_attachment_id.
 - connect_attachment_id: external Connect attachment id. Set this OR connect_attachment_key.
 - peer_address: peer (on-prem) IP address. FORCE-NEW. (required)
 - core_network_address: AWS-side IP address for the peering. FORCE-NEW. (default null = AWS-assigned)
 - inside_cidr_blocks: tunnel addressing CIDRs. Required when the parent Connect attachment's
 protocol is "NO_ENCAP". FORCE-NEW. (default null)
 - subnet_arn: subnet ARN for a NO_ENCAP Connect peer. FORCE-NEW. (default null)
 - bgp_options.peer_asn: on-prem BGP ASN (2-byte or 4-byte). (default null)
 - tags: per-peer tags, merged over var.tags. (default {})

 connect_peers = {
 dc1 = { connect_attachment_key = "sdwan", peer_address = "203.0.113.10", bgp_options = { peer_asn = 65000 } }
 }
EOT
 type = map(object({
 connect_attachment_key = optional(string)
 connect_attachment_id = optional(string)
 peer_address = string
 core_network_address = optional(string)
 inside_cidr_blocks = optional(list(string))
 subnet_arn = optional(string)
 bgp_options = optional(object({
 peer_asn = optional(number)
 }))
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.connect_peers: (v.connect_attachment_key != null) != (v.connect_attachment_id != null)])
 error_message = "Each connect_peers[*] must set exactly one of connect_attachment_key or connect_attachment_id."
 }
}

###############################################################################
# Site-to-Site VPN attachments (child collection — for_each over map(object))
#
# Attaches an EXISTING aws_vpn_connection (owned by terraform-aws-vpn) to the
# core network. This module does not create the VPN connection itself.
###############################################################################

variable "site_to_site_vpn_attachments" {
 description = <<EOT
Map of Site-to-Site VPN attachments keyed by a stable caller-chosen label,
each rendered as one aws_networkmanager_site_to_site_vpn_attachment. The key
appears in the site_to_site_vpn_attachment_ids output.

 - vpn_connection_arn: ARN of an EXISTING aws_vpn_connection. FORCE-NEW.
 Wire from terraform-aws-vpn (arn output). (required)
 - routing_policy_label: label applied for traffic routing decisions. FORCE-NEW. (default null)
 - tags: per-attachment tags, merged over var.tags. (default {})

 site_to_site_vpn_attachments = {
 branch1 = { vpn_connection_arn = module.vpn_branch1.arn }
 }
EOT
 type = map(object({
 vpn_connection_arn = string
 routing_policy_label = optional(string)
 tags = optional(map(string), {})
 }))
 default = {}
}

###############################################################################
# Direct Connect gateway attachments (child collection — for_each over map(object))
#
# Attaches an EXISTING Direct Connect gateway (owned by terraform-aws-dx) to the
# core network.
###############################################################################

variable "dx_gateway_attachments" {
 description = <<EOT
Map of Direct Connect gateway attachments keyed by a stable caller-chosen
label, each rendered as one aws_networkmanager_dx_gateway_attachment. The key
appears in the dx_gateway_attachment_ids output.

 - direct_connect_gateway_arn: ARN of an EXISTING Direct Connect gateway.
 Wire from terraform-aws-dx. (required)
 - edge_locations: one or more core network edge Regions to
 associate with this attachment. (required)
 - routing_policy_label: label applied for traffic routing decisions. FORCE-NEW. (default null)
 - tags: per-attachment tags, merged over var.tags. (default {})

 dx_gateway_attachments = {
 corp = { direct_connect_gateway_arn = module.dx.gateway_arn, edge_locations = ["us-east-1"] }
 }
EOT
 type = map(object({
 direct_connect_gateway_arn = string
 edge_locations = list(string)
 routing_policy_label = optional(string)
 tags = optional(map(string), {})
 }))
 default = {}
}

###############################################################################
# Transit Gateway registrations (child collection — for_each over map(object))
#
# Registers an EXISTING Transit Gateway (owned by terraform-aws-transit-gateway)
# into the global network. This is the FIRST step of migrating a TGW-based
# hub-and-spoke into Cloud WAN; it does not by itself create a data-plane path
# — see var.transit_gateway_peerings for that.
###############################################################################

variable "transit_gateway_registrations" {
 description = <<EOT
Map of Transit Gateway registrations keyed by a stable caller-chosen label,
each rendered as one aws_networkmanager_transit_gateway_registration. A
Transit Gateway can be registered into at most one global network. The key
appears in the transit_gateway_registration output (this resource exposes no
additional attributes beyond its own id).

 - transit_gateway_arn: ARN of an EXISTING Transit Gateway, owned by the
 SAME account as the global network. Wire from
 terraform-aws-transit-gateway (arn output). (required)

 transit_gateway_registrations = {
 legacy_hub = { transit_gateway_arn = module.tgw.arn }
 }
EOT
 type = map(object({
 transit_gateway_arn = string
 }))
 default = {}
}

###############################################################################
# Transit Gateway peerings (child collection — for_each over map(object))
#
# Creates the actual Cloud WAN <-> Transit Gateway peering connection (the
# data-plane link) between a core network edge and a registered TGW.
###############################################################################

variable "transit_gateway_peerings" {
 description = <<EOT
Map of Transit Gateway peering connections keyed by a stable caller-chosen
label, each rendered as one aws_networkmanager_transit_gateway_peering. The
key is referenced elsewhere as `peering_key` (in
var.transit_gateway_route_table_attachments) and appears in the
transit_gateway_peering_ids output.

NOTE: unlike an EC2 TGW peering attachment, this resource does NOT accept an
edge-location input — AWS computes the peering edge location automatically
from the TGW's own Region matched against the core network's configured edge
Regions (surfaced read-only in the transit_gateway_peering_edge_locations
output).

 - transit_gateway_arn: ARN of an EXISTING Transit Gateway. Wire from
 terraform-aws-transit-gateway (arn output). (required)
 - tags: per-peering tags, merged over var.tags. (default {})

 transit_gateway_peerings = {
 legacy_hub = { transit_gateway_arn = module.tgw.arn }
 }
EOT
 type = map(object({
 transit_gateway_arn = string
 tags = optional(map(string), {})
 }))
 default = {}
}

###############################################################################
# Transit Gateway route table attachments (child collection — for_each over
# map(object))
#
# Attaches a specific TGW route table (a spoke's routing domain) into the
# core network as its own segment-eligible attachment, so Cloud WAN policy
# can target individual TGW route tables rather than the whole TGW.
###############################################################################

variable "transit_gateway_route_table_attachments" {
 description = <<EOT
Map of Transit Gateway route table attachments keyed by a stable
caller-chosen label, each rendered as one
aws_networkmanager_transit_gateway_route_table_attachment. The key appears in
the transit_gateway_route_table_attachment_ids output.

 - peering_key: key in var.transit_gateway_peerings. Set this OR peering_id.
 - peering_id: external TGW peering id. Set this OR peering_key.
 - transit_gateway_route_table_arn: ARN of the TGW route table to attach.
 FORCE-NEW. Wire from
 terraform-aws-transit-gateway (route_table_arns output). (required)
 - routing_policy_label: label applied for traffic routing decisions. FORCE-NEW. (default null)
 - tags: per-attachment tags, merged over var.tags. (default {})

 transit_gateway_route_table_attachments = {
 spoke_a = { peering_key = "legacy_hub", transit_gateway_route_table_arn = module.tgw.route_table_arns["spoke"] }
 }
EOT
 type = map(object({
 peering_key = optional(string)
 peering_id = optional(string)
 transit_gateway_route_table_arn = string
 routing_policy_label = optional(string)
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.transit_gateway_route_table_attachments: (v.peering_key != null) != (v.peering_id != null)])
 error_message = "Each transit_gateway_route_table_attachments[*] must set exactly one of peering_key or peering_id."
 }
}

###############################################################################
# Customer gateway associations (child collection — for_each over map(object))
#
# Associates an EXISTING customer gateway (the on-prem VPN device identity,
# owned by terraform-aws-vpn) with a device (and optionally a link) so the
# Network Manager topology view reflects which physical device terminates
# which VPN.
###############################################################################

variable "customer_gateway_associations" {
 description = <<EOT
Map of customer gateway associations keyed by a stable caller-chosen label,
each rendered as one aws_networkmanager_customer_gateway_association. This
resource exposes no additional attributes; it purely wires topology metadata.

 - customer_gateway_arn: ARN of an EXISTING customer gateway. Wire from
 terraform-aws-vpn (customer_gateway_arn output). (required)
 - device_key / device_id: device this customer gateway is associated with.
 Set exactly one.
 - link_key / link_id: OPTIONAL link (must belong to the same device).
 Set at most one (both null omits the link).

 customer_gateway_associations = {
 branch1 = { customer_gateway_arn = module.vpn_branch1.customer_gateway_arn, device_key = "edge-01" }
 }
EOT
 type = map(object({
 customer_gateway_arn = string
 device_key = optional(string)
 device_id = optional(string)
 link_key = optional(string)
 link_id = optional(string)
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.customer_gateway_associations: (v.device_key != null) != (v.device_id != null)])
 error_message = "Each customer_gateway_associations[*] must set exactly one of device_key or device_id."
 }

 validation {
 condition = alltrue([for k, v in var.customer_gateway_associations: !(v.link_key != null && v.link_id != null)])
 error_message = "Each customer_gateway_associations[*] must set at most one of link_key or link_id."
 }
}

###############################################################################
# Prefix list associations (child collection — for_each over map(object))
#
# Associates an EC2-managed prefix list with the core network so it can be
# referenced BY ALIAS inside the core_network_policy_document (segment
# actions / attachment policy conditions), instead of hard-coding CIDRs.
###############################################################################

variable "prefix_list_associations" {
 description = <<EOT
Map of prefix-list associations keyed by a stable caller-chosen label, each
rendered as one aws_networkmanager_prefix_list_association. FORCE-NEW on every
field — there is no in-place update.

 - alias: alias used to reference this prefix list inside the
 core network policy document. Must start with a letter,
 be < 64 characters, and contain only letters and
 numbers. FORCE-NEW. (required)
 - prefix_list_arn: ARN of an EXISTING EC2 managed prefix list. Must be
 defined in the Cloud WAN HOME REGION (us-west-2) even
 though the association applies globally across all
 core network edges. FORCE-NEW. (required)

 prefix_list_associations = {
 corp_cidrs = { alias = "corpCidrs", prefix_list_arn = aws_ec2_managed_prefix_list.corp.arn }
 }
EOT
 type = map(object({
 alias = string
 prefix_list_arn = string
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.prefix_list_associations: can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", v.alias))])
 error_message = "Each prefix_list_associations[*].alias must start with a letter, be at most 64 characters, and contain only letters and numbers."
 }
}

###############################################################################
# Attachment routing policy labels (child collection — for_each over map(object))
#
# Applies a routing-policy label to an attachment OUTSIDE of attachment
# creation — the multi-account escape hatch for when only the core network
# owner account (not the attachment-creating account) can apply the label.
###############################################################################

variable "attachment_routing_policy_labels" {
 description = <<EOT
Map of routing-policy label assignments keyed by a stable caller-chosen
label, each rendered as one aws_networkmanager_attachment_routing_policy_label.
FORCE-NEW on every field. Prefer setting `routing_policy_label` directly on
the attachment resource (e.g. var.vpc_attachments[*].routing_policy_label)
when you own both accounts; use this collection only for the cross-account
case where the core network owner must apply the label independently.

 - attachment_id: id of an attachment of ANY type (this module's own,
 e.g. via the vpc_attachment_ids output, or
 external). FORCE-NEW. (required)
 - routing_policy_label: the routing policy label to apply. FORCE-NEW. (required)

 attachment_routing_policy_labels = {
 app = { attachment_id = module.this.vpc_attachment_ids["app"], routing_policy_label = "prod" }
 }
EOT
 type = map(object({
 attachment_id = string
 routing_policy_label = string
 }))
 default = {}
}

###############################################################################
# Attachment accepters (child collection — for_each over map(object))
#
# Cross-account attachments (created in a spoke account, owned by the core
# network account) require an explicit accept from the core-network-owning
# side before they carry traffic — mirrors the shared_directory / vpc_peering
# accepter pattern used elsewhere in this library.
###############################################################################

variable "attachment_accepters" {
 description = <<EOT
Map of cross-account attachment acceptances keyed by a stable caller-chosen
label, each rendered as one aws_networkmanager_attachment_accepter. Run this
in the core-network-owning account's provider to accept an attachment created
by a spoke account via a RAM share of the core network.

 - attachment_id: id of the pending attachment (any type). (required)
 - attachment_type: one of VPC | SITE_TO_SITE_VPN | CONNECT |
 TRANSIT_GATEWAY_ROUTE_TABLE | DIRECT_CONNECT_GATEWAY. (required)

 attachment_accepters = {
 spoke_a_vpc = { attachment_id = "attachment-0123456789abcdef0", attachment_type = "VPC" }
 }
EOT
 type = map(object({
 attachment_id = string
 attachment_type = string
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.attachment_accepters: contains(["VPC", "SITE_TO_SITE_VPN", "CONNECT", "TRANSIT_GATEWAY_ROUTE_TABLE", "DIRECT_CONNECT_GATEWAY"], v.attachment_type)])
 error_message = "Each attachment_accepters[*].attachment_type must be one of VPC, SITE_TO_SITE_VPN, CONNECT, TRANSIT_GATEWAY_ROUTE_TABLE, DIRECT_CONNECT_GATEWAY."
 }
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
 description = <<EOT
Map of tags to assign to the global network and core network and, merged with
each item's own tags, to every taggable child resource in this module (sites,
devices, links, and the six *_attachment types). These merge with
provider-level default_tags; resource tags win on key conflict. When var.name
is set it is applied as the Name tag on both keystones and overrides any Name
key supplied here. Not taggable in AWS: link_association, transit_gateway_
registration, customer_gateway_association, attachment_accepter, prefix_list_
association, and attachment_routing_policy_label.
EOT
 type = map(string)
 default = {}
}

variable "timeouts" {
 description = <<EOT
Optional operation timeouts applied to the two keystone resources (the global
network and the core network both support create/update/delete). Any field
left null falls back to the provider default (10m for the global network,
30m for the core network). The core network policy attachment does not
expose a configurable timeouts block in the provider schema — policy
propagation across every core network edge is asynchronous and not bounded
by this variable; see Architecture Notes for the eventual-consistency detail.

 - create: max duration for creation.
 - update: max duration for updates.
 - delete: max duration for deletion.
EOT
 type = object({
 create = optional(string)
 update = optional(string)
 delete = optional(string)
 })
 default = {}
}
