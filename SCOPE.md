# terraform-aws-network-manager — SCOPE

Composite module for **AWS Network Manager / Cloud WAN** — a global-scale,
SD-WAN-like backbone that unifies VPCs, Transit Gateways, Direct Connect,
Site-to-Site VPN, and on-prem SD-WAN devices behind a single, centrally
governed routing policy. Appropriate for multi-Region, multi-account network
topologies where a flat mesh of VPC peerings or per-Region Transit Gateways
has become unmanageable.

- **Module type:** Composite
- **Primary resource (keystone):** `aws_networkmanager_global_network.this`
- **Secondary keystone:** `aws_networkmanager_core_network.this` (the actual
  Cloud WAN backbone most cross-module wiring targets)

## In-scope resources (19 resource types)

Most of these are `*_attachment` (or attachment-adjacent) resource types
representing the different ways a network can connect INTO the Cloud WAN core
network. Two keystones, five topology/inventory resources, and twelve
attachment/attachment-support resources:

**Keystones (3):**
- `aws_networkmanager_global_network` — keystone; the account-wide container
- `aws_networkmanager_core_network` — singleton; the Cloud WAN backbone itself
- `aws_networkmanager_core_network_policy_attachment` — conditional singleton;
  deploys the segments/routing policy JSON to the core network

**Physical topology / inventory (4):**
- `aws_networkmanager_site` — a physical location (data center, office)
- `aws_networkmanager_device` — a physical/virtual appliance at a site
- `aws_networkmanager_link` — the physical/ISP circuit at a site
- `aws_networkmanager_link_association` — binds a link to a device

**Connectivity attachments — the different ways a network joins the core
network (7):**
- `aws_networkmanager_vpc_attachment` — a VPC (most common attachment type)
- `aws_networkmanager_connect_attachment` — SD-WAN overlay (GRE / no-encap)
  riding on a VPC or Transit Gateway transport attachment
- `aws_networkmanager_connect_peer` — the BGP session over a Connect attachment
- `aws_networkmanager_site_to_site_vpn_attachment` — an existing Site-to-Site
  VPN connection
- `aws_networkmanager_dx_gateway_attachment` — an existing Direct Connect
  gateway
- `aws_networkmanager_transit_gateway_registration` — registers an existing
  TGW into the global network (topology step, not a data-plane attachment)
- `aws_networkmanager_transit_gateway_peering` — the actual Cloud WAN <-> TGW
  data-plane peering
- `aws_networkmanager_transit_gateway_route_table_attachment` — attaches a
  single TGW route table's routing domain as its own segment-eligible
  attachment

**Attachment support / governance (5):**
- `aws_networkmanager_customer_gateway_association` — topology metadata
  linking an existing customer gateway to a device/link
- `aws_networkmanager_prefix_list_association` — references an EC2 managed
  prefix list by alias inside the policy document
- `aws_networkmanager_attachment_routing_policy_label` — applies a routing
  label to an attachment outside of attachment creation (cross-account case)
- `aws_networkmanager_attachment_accepter` — accepts a cross-account
  attachment on behalf of the core-network-owning account

## Out-of-scope resources (consumed by reference)

- **Transit Gateway** (`aws_ec2_transit_gateway`) — from `terraform-aws-transit-gateway`,
  referenced by ARN in `transit_gateway_registrations` / `transit_gateway_peerings`
- **Transit Gateway route table** — from `terraform-aws-transit-gateway`,
  referenced by ARN in `transit_gateway_route_table_attachments`
- **VPC / subnets** — from `terraform-aws-vpc`, referenced by ARN in `vpc_attachments`
- **Site-to-Site VPN connection + customer gateway** — from `terraform-aws-vpn`,
  referenced by ARN in `site_to_site_vpn_attachments` / `customer_gateway_associations`
- **Direct Connect gateway** — from `terraform-aws-dx`, referenced by ARN in
  `dx_gateway_attachments`
- **EC2 managed prefix list** — referenced by ARN in `prefix_list_associations`
  (owned by whichever module manages the caller's prefix lists; not a
  Network Manager resource)
- **`aws_networkmanager_core_network_policy_document` data source** — this is
  a value-producing data source, not infrastructure. Callers compose the
  policy document with it and pass the resulting `.json` into
  `core_network_policy_document`; it is intentionally NOT rendered by this
  module so the caller retains full control over segment/routing design.

## Consumes

| Input | Type | Source module |
|---|---|---|
| `vpc_attachments[*].vpc_arn` | `string` (VPC ARN) | `terraform-aws-vpc` |
| `vpc_attachments[*].subnet_arns` | `list(string)` (subnet ARNs) | `terraform-aws-vpc` |
| `site_to_site_vpn_attachments[*].vpn_connection_arn` | `string` | `terraform-aws-vpn` |
| `customer_gateway_associations[*].customer_gateway_arn` | `string` | `terraform-aws-vpn` |
| `dx_gateway_attachments[*].direct_connect_gateway_arn` | `string` | `terraform-aws-dx` |
| `transit_gateway_registrations[*].transit_gateway_arn` | `string` | `terraform-aws-transit-gateway` |
| `transit_gateway_peerings[*].transit_gateway_arn` | `string` | `terraform-aws-transit-gateway` |
| `transit_gateway_route_table_attachments[*].transit_gateway_route_table_arn` | `string` | `terraform-aws-transit-gateway` |
| `prefix_list_associations[*].prefix_list_arn` | `string` | caller-managed `aws_ec2_managed_prefix_list` |
| `core_network_policy_document` | `string` (JSON) | caller, ideally built via the `aws_networkmanager_core_network_policy_document` data source |

## Required IAM permissions

Least-privilege action list for the principal running this module (create /
read / update / delete across the resource set above):

| Action | Required for |
|---|---|
| `networkmanager:CreateGlobalNetwork`, `networkmanager:DescribeGlobalNetworks`, `networkmanager:DeleteGlobalNetwork`, `networkmanager:UpdateGlobalNetwork`, `networkmanager:TagResource`, `networkmanager:UntagResource` | Global network lifecycle |
| `networkmanager:CreateCoreNetwork`, `networkmanager:GetCoreNetwork`, `networkmanager:UpdateCoreNetwork`, `networkmanager:DeleteCoreNetwork` | Core network lifecycle |
| `networkmanager:PutCoreNetworkPolicy`, `networkmanager:GetCoreNetworkPolicy`, `networkmanager:GetCoreNetworkChangeSet`, `networkmanager:GetCoreNetworkChangeEvents`, `networkmanager:ExecuteCoreNetworkChangeSet`, `networkmanager:RestoreCoreNetworkPolicyVersion` | Policy attachment / change-set propagation |
| `networkmanager:CreateSite`, `networkmanager:GetSites`, `networkmanager:UpdateSite`, `networkmanager:DeleteSite` | Sites |
| `networkmanager:CreateDevice`, `networkmanager:GetDevices`, `networkmanager:UpdateDevice`, `networkmanager:DeleteDevice` | Devices |
| `networkmanager:CreateLink`, `networkmanager:GetLinks`, `networkmanager:UpdateLink`, `networkmanager:DeleteLink` | Links |
| `networkmanager:AssociateLink`, `networkmanager:DisassociateLink`, `networkmanager:GetLinkAssociations` | Link associations |
| `networkmanager:CreateVpcAttachment`, `networkmanager:GetVpcAttachment`, `networkmanager:DeleteAttachment`, `networkmanager:UpdateVpcAttachment` | VPC attachments |
| `networkmanager:CreateConnectAttachment`, `networkmanager:GetConnectAttachment` | Connect attachments |
| `networkmanager:CreateConnectPeer`, `networkmanager:GetConnectPeer`, `networkmanager:DeleteConnectPeer` | Connect peers |
| `networkmanager:CreateSiteToSiteVpnAttachment`, `networkmanager:GetSiteToSiteVpnAttachment` | Site-to-Site VPN attachments |
| `networkmanager:CreateDirectConnectGatewayAttachment`, `networkmanager:GetDirectConnectGatewayAttachment` | Direct Connect gateway attachments |
| `networkmanager:RegisterTransitGateway`, `networkmanager:DeregisterTransitGateway`, `networkmanager:GetTransitGatewayRegistrations` | TGW registrations |
| `networkmanager:CreateTransitGatewayPeering`, `networkmanager:GetTransitGatewayPeering`, `networkmanager:DeleteAttachment` | TGW peerings |
| `networkmanager:CreateTransitGatewayRouteTableAttachment`, `networkmanager:GetTransitGatewayRouteTableAttachment` | TGW route table attachments |
| `networkmanager:AssociateCustomerGateway`, `networkmanager:DisassociateCustomerGateway`, `networkmanager:GetCustomerGatewayAssociations` | Customer gateway associations |
| `networkmanager:AssociateNetworkResource` (managed-prefix-list variant) / `ec2:GetManagedPrefixListAssociations`-equivalent Network Manager actions | Prefix list associations |
| `networkmanager:PutAttachmentRoutingPolicyLabel`, `networkmanager:DeleteAttachmentRoutingPolicyLabel` | Routing policy labels |
| `networkmanager:AcceptAttachment` | Attachment accepters (run in the core-network-owning account) |
| `ec2:DescribeVpcs`, `ec2:DescribeSubnets` | Read-back validation for VPC attachments |

No `iam:PassRole` is required — Network Manager does not assume a service
role on the caller's behalf for any resource in this module's scope. A
**service-linked role** (`AWSServiceRoleForNetworkManager`) IS auto-created by
AWS on first use of the global network (see AWS Prerequisites).

## AWS Prerequisites

- **Service-linked role.** AWS auto-creates
  `AWSServiceRoleForNetworkManager` (permissions boundary
  `AWSNetworkManagerServiceRolePolicy`) the first time a global network is
  created in the account. The executing principal needs
  `iam:CreateServiceLinkedRole` scoped to that role the first time only.
- **Cloud WAN home Region for prefix lists.** `aws_networkmanager_
  prefix_list_association` requires the referenced EC2 managed prefix list to
  be defined in **us-west-2** (the documented Cloud WAN home Region) even
  though the resulting policy reference applies globally across every core
  network edge Region. This is an AWS platform constraint, not a
  provider/module limitation.
- **One global network per Region is NOT the model** — a global network and
  its core network are **account-wide, multi-Region** constructs; do not
  create one global network per Region the way you would for a VPC.
- **Core network requires a LIVE policy before most attachments.** A brand
  new core network has no policy at all; `aws_networkmanager_vpc_attachment`
  (and most other attachment types) will fail to create until a policy is
  LIVE. Either supply a complete `core_network_policy_document` up front, or
  use the two-pass `create_base_policy = true` pattern (see Provider gotchas).
- **Quotas.** Default quotas include 5 global networks per account, 1 core
  network per global network, 10,000 attachments per core network (soft,
  raisable), and per-attachment-type sub-limits — check current values via
  Service Quotas (`networkmanager` service) before large migrations.
- **Direct Connect gateways associated with a core network cannot also be
  associated with a Virtual Private Gateway** in the same configuration —
  plan the DX migration path before cutting over.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` / `arn` | Global network id/ARN | Any module needing the account-wide container reference |
| `global_network_id` | Alias of `id` | `transit_gateway_registrations`, `customer_gateway_associations` callers |
| `core_network_id` / `core_network_arn` | Core network id/ARN | Every attachment resource created OUTSIDE this module; RAM shares |
| `core_network_edges` / `core_network_segments` | Computed policy state | Operators verifying policy propagation |
| `site_ids` / `site_arns` | Map by key | `devices`, `links` (via `*_key`) |
| `device_ids` / `device_arns` | Map by key | `link_associations`, `customer_gateway_associations` |
| `link_ids` / `link_arns` | Map by key | `link_associations`, `customer_gateway_associations` |
| `vpc_attachment_ids` / `vpc_attachment_arns` | Map by key | `connect_attachments` (as transport), `attachment_accepters`, `attachment_routing_policy_labels` |
| `connect_attachment_ids` / `connect_attachment_arns` | Map by key | `connect_peers` |
| `connect_peer_ids` / `connect_peer_arns` | Map by key | Operators / on-prem device configuration |
| `site_to_site_vpn_attachment_ids` / `_arns` | Map by key | `attachment_accepters` |
| `dx_gateway_attachment_ids` / `_arns` | Map by key | `attachment_accepters` |
| `transit_gateway_peering_ids` / `_arns` | Map by key | `transit_gateway_route_table_attachments` (as `peering_key`) |
| `transit_gateway_route_table_attachment_ids` / `_arns` | Map by key | `attachment_accepters` |
| `tags_all` | Merged tags on the global network | Governance / audit |

## Provider gotchas

- **Attachments require a LIVE core network policy first.** None of the
  `*_attachment` resources reference the policy attachment's attributes, so
  Terraform will NOT automatically order attachment creation after the
  policy — this module adds an explicit `depends_on` from every attachment
  resource to `aws_networkmanager_core_network_policy_attachment.this` to
  prevent a race. When `core_network_policy_document` is null, use
  `create_base_policy = true` on the core network to unblock attachment
  creation, then apply the real policy in a second `terraform apply`.
- **Policy propagation is asynchronous.** Applying
  `aws_networkmanager_core_network_policy_attachment` runs a change-set
  across every core network edge; the Terraform apply returns once the
  change-set is EXECUTED, but individual edges can take additional time to
  converge. Do not assume routes are live the instant `terraform apply`
  completes — verify `core_network_edges`/`state` before cutting traffic.
- **Deleting the policy attachment does NOT revert the policy** (AWS
  behavior) — the core network keeps its last-applied LIVE policy. To roll
  back, apply a new policy attachment with the prior JSON, not a `destroy`.
- **`aws_networkmanager_transit_gateway_peering` has no edge-location
  input** — unlike an EC2 TGW peering attachment, AWS computes the edge
  location automatically by matching the TGW's Region against the core
  network's configured edge Regions. Surfaced read-only via
  `transit_gateway_peering_edge_locations`.
- **Cross-account attachments need an explicit accepter.** An attachment
  created in a spoke account via a RAM share of the core network sits
  PENDING_ATTACHMENT_ACCEPTANCE until `aws_networkmanager_attachment_accepter`
  runs in the core-network-owning account's provider — mirrors the
  `shared_directory` / `vpc_peering` accepter pattern used elsewhere in this
  library.
- **`routing_policy_label` and most identifying fields are FORCE-NEW** across
  the attachment resource family — changing them recreates the attachment
  (and its traffic path). Plan attachment changes as blue/green cutovers, not
  in-place edits, for anything carrying production traffic.
- **`tags` vs. `default_tags`.** Every taggable resource in this module
  passes `tags` straight through; provider-level `default_tags` merges in
  automatically with resource tags winning key conflicts. Not taggable in
  AWS: `link_association`, `transit_gateway_registration`,
  `customer_gateway_association`, `attachment_accepter`,
  `prefix_list_association`, `attachment_routing_policy_label`.
- **Prefix list Region constraint** — see AWS Prerequisites; a common
  first-run failure is defining the managed prefix list in the wrong Region.

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| VPC attachment DNS support | `true` | `options.dns_support = false` per attachment |
| VPC attachment appliance mode / IPv6 / SG-referencing | `false` (explicit opt-in) | set the relevant `options.*` field `true` per attachment |
| Segment isolation | Documented design principle: build `core_network_policy_document` with `isolate-attachments = true` and deny-by-default inter-segment routing (see the variable's description) | caller's policy JSON — this module does not template the policy, so the caller must apply the principle explicitly |
| Cross-account attachments | Require an explicit `aws_networkmanager_attachment_accepter` — never auto-accepted by this module | n/a — there is no auto-accept flag in this module's scope |
| Attachment routing labels for governance | Optional, off by default (`attachment_routing_policy_labels = {}`) | populate the map to apply labels |

## Design decisions

- **Two keystones, not one.** Most Casey's composites have a single primary
  resource, but Cloud WAN genuinely has two: the `global_network` (an inert
  account-wide container) and the `core_network` (the actual routing
  backbone). Both are exposed as primary outputs (`id`/`arn` for the global
  network, `core_network_id`/`core_network_arn` for the core network) since
  downstream modules wire to whichever one they need.
- **The policy JSON is accepted as an opaque string, not templated.** Cloud
  WAN policy documents are large, highly variable JSON structures (segments,
  segment-actions, attachment-policy rules, service-insertion). Rather than
  attempting a lossy deeply-typed HCL re-encoding of the entire policy
  schema inside this module, the module accepts `core_network_policy_document`
  as a string and documents the `aws_networkmanager_core_network_policy_
  document` data source as the recommended way to BUILD that string in the
  caller. This keeps the module boundary honest: it owns the *attachment*
  and *plumbing* resources, not policy authoring.
- **`*_key` / `*_id` dual-reference pattern.** Every cross-reference to a
  sibling collection created by this module (site, device, link, attachment,
  peering) accepts either a local `*_key` (resolved against this module's own
  resources) or an external `*_id`/`*_arn`, mirroring the established
  `terraform-aws-transit-gateway` pattern — this lets one call attach both
  module-managed sites/devices AND already-existing ones.
- **Four resources added beyond the initial design pass** —
  `transit_gateway_route_table_attachment`, `customer_gateway_association`,
  `prefix_list_association`, and `attachment_routing_policy_label` — were
  confirmed against the live `hashicorp/aws` v6.54.0 schema during authoring
  and folded in as first-class child collections so the module's 19-resource
  scope is complete rather than partial.
