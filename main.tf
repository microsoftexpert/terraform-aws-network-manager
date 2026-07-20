###############################################################################
# terraform-aws-network-manager — main
#
# Keystones: aws_networkmanager_global_network.this (account-wide container),
# aws_networkmanager_core_network.this (singleton Cloud WAN backbone), and the
# conditional aws_networkmanager_core_network_policy_attachment.this (created
# only when var.core_network_policy_document is supplied).
#
# Every *_attachment resource requires the core network to already have a LIVE
# policy (either the base policy from create_base_policy, or the real policy
# from core_network_policy_document) before AWS will accept it — this is
# enforced with an explicit depends_on below rather than left to accidental
# reference ordering, since none of the attachment resources reference the
# policy attachment's own attributes.
###############################################################################

locals {
 tags = var.name != null ? merge(var.tags, { Name = var.name }): var.tags

 # site_id resolution: an item's own *_id wins if set, otherwise resolve the
 # *_key against this module's own aws_networkmanager_site.this map.
 site_ids = { for k, v in aws_networkmanager_site.this: k => v.id }
}

###############################################################################
# Global network (keystone 1)
###############################################################################

resource "aws_networkmanager_global_network" "this" {
 description = var.global_network_description

 tags = local.tags

 dynamic "timeouts" {
 for_each = (var.timeouts.create != null || var.timeouts.update != null || var.timeouts.delete != null) ? [var.timeouts]: []
 content {
 create = try(timeouts.value.create, null)
 update = try(timeouts.value.update, null)
 delete = try(timeouts.value.delete, null)
 }
 }
}

###############################################################################
# Core network (keystone 2 — singleton Cloud WAN backbone)
#
# base_policy_document / base_policy_regions / create_base_policy exist solely
# to break the chicken-and-egg problem: a real policy with static routes to
# attachment ids cannot be applied until the attachments exist, and the
# attachments cannot be created until a LIVE policy exists. See var.
# create_base_policy for the two-pass pattern.
###############################################################################

resource "aws_networkmanager_core_network" "this" {
 global_network_id = aws_networkmanager_global_network.this.id
 description = var.core_network_description

 create_base_policy = var.create_base_policy
 base_policy_document = var.base_policy_document
 base_policy_regions = var.base_policy_regions

 tags = local.tags

 dynamic "timeouts" {
 for_each = (var.timeouts.create != null || var.timeouts.update != null || var.timeouts.delete != null) ? [var.timeouts]: []
 content {
 create = try(timeouts.value.create, null)
 update = try(timeouts.value.update, null)
 delete = try(timeouts.value.delete, null)
 }
 }
}

###############################################################################
# Core network policy attachment (conditional singleton)
#
# Deploying a policy triggers an asynchronous change-set across every core
# network edge — NOT instantaneous. Deleting this resource does not revert the
# policy to a prior version (AWS behavior, not a limitation of this module).
###############################################################################

resource "aws_networkmanager_core_network_policy_attachment" "this" {
 for_each = var.core_network_policy_document != null ? { this = true }: {}

 core_network_id = aws_networkmanager_core_network.this.id
 policy_document = var.core_network_policy_document
}

###############################################################################
# Sites
###############################################################################

resource "aws_networkmanager_site" "this" {
 for_each = var.sites

 global_network_id = aws_networkmanager_global_network.this.id
 description = each.value.description

 dynamic "location" {
 for_each = each.value.location != null ? [each.value.location]: []
 content {
 address = try(location.value.address, null)
 latitude = try(location.value.latitude, null)
 longitude = try(location.value.longitude, null)
 }
 }

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# Devices
###############################################################################

resource "aws_networkmanager_device" "this" {
 for_each = var.devices

 global_network_id = aws_networkmanager_global_network.this.id
 site_id = coalesce(each.value.site_id,
 try(local.site_ids[each.value.site_key], null))

 description = each.value.description
 model = each.value.model
 vendor = each.value.vendor
 type = each.value.type
 serial_number = each.value.serial_number

 dynamic "aws_location" {
 for_each = each.value.aws_location != null ? [each.value.aws_location]: []
 content {
 subnet_arn = try(aws_location.value.subnet_arn, null)
 zone = try(aws_location.value.zone, null)
 }
 }

 dynamic "location" {
 for_each = each.value.location != null ? [each.value.location]: []
 content {
 address = try(location.value.address, null)
 latitude = try(location.value.latitude, null)
 longitude = try(location.value.longitude, null)
 }
 }

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# Links
###############################################################################

resource "aws_networkmanager_link" "this" {
 for_each = var.links

 global_network_id = aws_networkmanager_global_network.this.id
 site_id = coalesce(each.value.site_id,
 try(local.site_ids[each.value.site_key], null))

 description = each.value.description
 provider_name = each.value.provider_name
 type = each.value.type

 bandwidth {
 upload_speed = try(each.value.bandwidth.upload_speed, null)
 download_speed = try(each.value.bandwidth.download_speed, null)
 }

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# Link associations
###############################################################################

resource "aws_networkmanager_link_association" "this" {
 for_each = var.link_associations

 global_network_id = aws_networkmanager_global_network.this.id
 device_id = coalesce(each.value.device_id,
 try(aws_networkmanager_device.this[each.value.device_key].id, null))
 link_id = coalesce(each.value.link_id,
 try(aws_networkmanager_link.this[each.value.link_key].id, null))
}

###############################################################################
# VPC attachments
#
# Requires a LIVE core network policy (base or real) — see the module header.
###############################################################################

resource "aws_networkmanager_vpc_attachment" "this" {
 for_each = var.vpc_attachments

 core_network_id = aws_networkmanager_core_network.this.id
 vpc_arn = each.value.vpc_arn # FORCE-NEW
 subnet_arns = each.value.subnet_arns

 dynamic "options" {
 for_each = each.value.options != null ? [each.value.options]: []
 content {
 appliance_mode_support = try(options.value.appliance_mode_support, false)
 dns_support = try(options.value.dns_support, true)
 ipv6_support = try(options.value.ipv6_support, false)
 security_group_referencing_support = try(options.value.security_group_referencing_support, false)
 }
 }

 routing_policy_label = each.value.routing_policy_label # FORCE-NEW

 tags = merge(var.tags, each.value.tags)

 depends_on = [aws_networkmanager_core_network_policy_attachment.this]
}

###############################################################################
# Connect attachments (SD-WAN overlay on top of a VPC/TGW transport attachment)
###############################################################################

resource "aws_networkmanager_connect_attachment" "this" {
 for_each = var.connect_attachments

 core_network_id = aws_networkmanager_core_network.this.id
 edge_location = each.value.edge_location
 transport_attachment_id = coalesce(each.value.transport_attachment_id,
 try(aws_networkmanager_vpc_attachment.this[each.value.transport_attachment_key].id, null))

 options {
 protocol = each.value.options.protocol # FORCE-NEW
 }

 routing_policy_label = each.value.routing_policy_label # FORCE-NEW

 tags = merge(var.tags, each.value.tags)

 depends_on = [aws_networkmanager_core_network_policy_attachment.this]
}

###############################################################################
# Connect peers (BGP sessions over a Connect attachment)
###############################################################################

resource "aws_networkmanager_connect_peer" "this" {
 for_each = var.connect_peers

 connect_attachment_id = coalesce(each.value.connect_attachment_id,
 try(aws_networkmanager_connect_attachment.this[each.value.connect_attachment_key].id, null))
 peer_address = each.value.peer_address # FORCE-NEW
 core_network_address = each.value.core_network_address # FORCE-NEW
 inside_cidr_blocks = each.value.inside_cidr_blocks # FORCE-NEW
 subnet_arn = each.value.subnet_arn # FORCE-NEW

 dynamic "bgp_options" {
 for_each = each.value.bgp_options != null ? [each.value.bgp_options]: []
 content {
 peer_asn = try(bgp_options.value.peer_asn, null)
 }
 }

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# Site-to-Site VPN attachments (attaches an EXISTING aws_vpn_connection)
###############################################################################

resource "aws_networkmanager_site_to_site_vpn_attachment" "this" {
 for_each = var.site_to_site_vpn_attachments

 core_network_id = aws_networkmanager_core_network.this.id
 vpn_connection_arn = each.value.vpn_connection_arn # FORCE-NEW

 routing_policy_label = each.value.routing_policy_label # FORCE-NEW

 tags = merge(var.tags, each.value.tags)

 depends_on = [aws_networkmanager_core_network_policy_attachment.this]
}

###############################################################################
# Direct Connect gateway attachments (attaches an EXISTING DX gateway)
###############################################################################

resource "aws_networkmanager_dx_gateway_attachment" "this" {
 for_each = var.dx_gateway_attachments

 core_network_id = aws_networkmanager_core_network.this.id
 direct_connect_gateway_arn = each.value.direct_connect_gateway_arn # FORCE-NEW
 edge_locations = each.value.edge_locations

 routing_policy_label = each.value.routing_policy_label # FORCE-NEW

 tags = merge(var.tags, each.value.tags)

 depends_on = [aws_networkmanager_core_network_policy_attachment.this]
}

###############################################################################
# Transit Gateway registrations (registers an EXISTING TGW into the global
# network — the first step of migrating a TGW hub into Cloud WAN)
###############################################################################

resource "aws_networkmanager_transit_gateway_registration" "this" {
 for_each = var.transit_gateway_registrations

 global_network_id = aws_networkmanager_global_network.this.id
 transit_gateway_arn = each.value.transit_gateway_arn
}

###############################################################################
# Transit Gateway peerings (the actual Cloud WAN <-> TGW data-plane link)
###############################################################################

resource "aws_networkmanager_transit_gateway_peering" "this" {
 for_each = var.transit_gateway_peerings

 core_network_id = aws_networkmanager_core_network.this.id
 transit_gateway_arn = each.value.transit_gateway_arn

 tags = merge(var.tags, each.value.tags)

 depends_on = [aws_networkmanager_core_network_policy_attachment.this]
}

###############################################################################
# Transit Gateway route table attachments (attach a single TGW route table's
# routing domain into the core network as its own segment-eligible attachment)
###############################################################################

resource "aws_networkmanager_transit_gateway_route_table_attachment" "this" {
 for_each = var.transit_gateway_route_table_attachments

 peering_id = coalesce(each.value.peering_id,
 try(aws_networkmanager_transit_gateway_peering.this[each.value.peering_key].id, null))
 transit_gateway_route_table_arn = each.value.transit_gateway_route_table_arn # FORCE-NEW

 routing_policy_label = each.value.routing_policy_label # FORCE-NEW

 tags = merge(var.tags, each.value.tags)
}

###############################################################################
# Customer gateway associations (topology metadata only — associates an
# EXISTING customer gateway with a device and optionally a link)
###############################################################################

resource "aws_networkmanager_customer_gateway_association" "this" {
 for_each = var.customer_gateway_associations

 global_network_id = aws_networkmanager_global_network.this.id
 customer_gateway_arn = each.value.customer_gateway_arn
 device_id = coalesce(each.value.device_id,
 try(aws_networkmanager_device.this[each.value.device_key].id, null))
 link_id = coalesce(each.value.link_id,
 try(aws_networkmanager_link.this[each.value.link_key].id, null),)
}

###############################################################################
# Prefix list associations (references an EC2 managed prefix list by alias
# inside the core network policy document)
###############################################################################

resource "aws_networkmanager_prefix_list_association" "this" {
 for_each = var.prefix_list_associations

 core_network_id = aws_networkmanager_core_network.this.id # FORCE-NEW
 prefix_list_alias = each.value.alias # FORCE-NEW
 prefix_list_arn = each.value.prefix_list_arn # FORCE-NEW
}

###############################################################################
# Attachment routing policy labels (multi-account escape hatch — applies a
# label to an attachment from the core-network-owner side)
###############################################################################

resource "aws_networkmanager_attachment_routing_policy_label" "this" {
 for_each = var.attachment_routing_policy_labels

 attachment_id = each.value.attachment_id # FORCE-NEW
 core_network_id = aws_networkmanager_core_network.this.id # FORCE-NEW
 routing_policy_label = each.value.routing_policy_label # FORCE-NEW
}

###############################################################################
# Attachment accepters (cross-account attachment acceptance — run in the
# core-network-owning account's provider)
###############################################################################

resource "aws_networkmanager_attachment_accepter" "this" {
 for_each = var.attachment_accepters

 attachment_id = each.value.attachment_id
 attachment_type = each.value.attachment_type

 dynamic "timeouts" {
 for_each = var.timeouts.create != null ? [var.timeouts]: []
 content {
 create = timeouts.value.create
 }
 }
}
