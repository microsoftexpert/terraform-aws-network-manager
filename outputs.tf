###############################################################################
# terraform-aws-network-manager — outputs
#
# Primary outputs are the global network's id + arn (the keystone container),
# plus the core network's id + arn (the Cloud WAN backbone most cross-module
# wiring actually targets). Every child collection surfaces a key => id map
# and, where the resource exposes one, a key => arn map.
###############################################################################

###############################################################################
# Primary outputs (global network — id + arn)
###############################################################################

output "id" {
 description = "The ID of the global network (global-network-...)."
 value = aws_networkmanager_global_network.this.id
}

output "arn" {
 description = "The ARN of the global network (cross-resource reference type: arn:aws:networkmanager::<account>:global-network/<id>)."
 value = aws_networkmanager_global_network.this.arn
}

output "global_network_id" {
 description = "Alias of id, for explicit cross-module wiring (terraform-aws-transit-gateway registrations, terraform-aws-vpn customer gateway associations)."
 value = aws_networkmanager_global_network.this.id
}

###############################################################################
# Core network (the Cloud WAN backbone)
###############################################################################

output "core_network_id" {
 description = "The ID of the core network (core-network-...). Consumed by every *_attachment resource that references this module's backbone from outside it."
 value = aws_networkmanager_core_network.this.id
}

output "core_network_arn" {
 description = "The ARN of the core network — the cross-resource reference type for attachments and RAM shares created OUTSIDE this module."
 value = aws_networkmanager_core_network.this.arn
}

output "core_network_state" {
 description = "Current state of the core network (e.g. AVAILABLE)."
 value = aws_networkmanager_core_network.this.state
}

output "core_network_edges" {
 description = "List of edge objects (asn, edge_location, inside_cidr_blocks) detailing the Regions where this core network operates, as defined by the attached policy document."
 value = aws_networkmanager_core_network.this.edges
}

output "core_network_segments" {
 description = "List of segment objects (name, edge_locations, shared_segments) defined by the attached policy document."
 value = aws_networkmanager_core_network.this.segments
}

output "core_network_policy_attachment_state" {
 description = "State of the applied core network policy (null when var.core_network_policy_document was not supplied)."
 value = try(aws_networkmanager_core_network_policy_attachment.this["this"].state, null)
}

###############################################################################
# Sites / devices / links / link associations
###############################################################################

output "site_ids" {
 description = "Map of site key => site id."
 value = { for k, v in aws_networkmanager_site.this: k => v.id }
}

output "site_arns" {
 description = "Map of site key => site ARN."
 value = { for k, v in aws_networkmanager_site.this: k => v.arn }
}

output "device_ids" {
 description = "Map of device key => device id."
 value = { for k, v in aws_networkmanager_device.this: k => v.id }
}

output "device_arns" {
 description = "Map of device key => device ARN."
 value = { for k, v in aws_networkmanager_device.this: k => v.arn }
}

output "link_ids" {
 description = "Map of link key => link id."
 value = { for k, v in aws_networkmanager_link.this: k => v.id }
}

output "link_arns" {
 description = "Map of link key => link ARN."
 value = { for k, v in aws_networkmanager_link.this: k => v.arn }
}

output "link_association_ids" {
 description = "Map of link association key => link association id."
 value = { for k, v in aws_networkmanager_link_association.this: k => v.id }
}

###############################################################################
# VPC / Connect / Connect peer attachments
###############################################################################

output "vpc_attachment_ids" {
 description = "Map of VPC attachment key => attachment id. Feed into transit_gateway_route_table_attachments / attachment_accepters / attachment_routing_policy_labels for cross-references."
 value = { for k, v in aws_networkmanager_vpc_attachment.this: k => v.id }
}

output "vpc_attachment_arns" {
 description = "Map of VPC attachment key => attachment ARN."
 value = { for k, v in aws_networkmanager_vpc_attachment.this: k => v.arn }
}

output "connect_attachment_ids" {
 description = "Map of Connect attachment key => attachment id."
 value = { for k, v in aws_networkmanager_connect_attachment.this: k => v.id }
}

output "connect_attachment_arns" {
 description = "Map of Connect attachment key => attachment ARN."
 value = { for k, v in aws_networkmanager_connect_attachment.this: k => v.arn }
}

output "connect_peer_ids" {
 description = "Map of Connect peer key => Connect peer id."
 value = { for k, v in aws_networkmanager_connect_peer.this: k => v.id }
}

output "connect_peer_arns" {
 description = "Map of Connect peer key => Connect peer ARN."
 value = { for k, v in aws_networkmanager_connect_peer.this: k => v.arn }
}

output "connect_peer_configurations" {
 description = "Map of Connect peer key => generated peer configuration. SENSITIVE — may include tunnel addressing detail for on-prem device configuration."
 value = { for k, v in aws_networkmanager_connect_peer.this: k => v.configuration }
 sensitive = true
}

###############################################################################
# Site-to-Site VPN / Direct Connect gateway attachments
###############################################################################

output "site_to_site_vpn_attachment_ids" {
 description = "Map of Site-to-Site VPN attachment key => attachment id."
 value = { for k, v in aws_networkmanager_site_to_site_vpn_attachment.this: k => v.id }
}

output "site_to_site_vpn_attachment_arns" {
 description = "Map of Site-to-Site VPN attachment key => attachment ARN."
 value = { for k, v in aws_networkmanager_site_to_site_vpn_attachment.this: k => v.arn }
}

output "dx_gateway_attachment_ids" {
 description = "Map of Direct Connect gateway attachment key => attachment id."
 value = { for k, v in aws_networkmanager_dx_gateway_attachment.this: k => v.id }
}

output "dx_gateway_attachment_arns" {
 description = "Map of Direct Connect gateway attachment key => attachment ARN."
 value = { for k, v in aws_networkmanager_dx_gateway_attachment.this: k => v.arn }
}

###############################################################################
# Transit Gateway registrations / peerings / route table attachments
###############################################################################

output "transit_gateway_registration_keys" {
 description = "Set of transit gateway registration keys successfully registered into the global network (this resource exposes no id/arn of its own beyond the composite global_network_id + transit_gateway_arn)."
 value = keys(aws_networkmanager_transit_gateway_registration.this)
}

output "transit_gateway_peering_ids" {
 description = "Map of Transit Gateway peering key => peering id. Consumed by transit_gateway_route_table_attachments[*].peering_key."
 value = { for k, v in aws_networkmanager_transit_gateway_peering.this: k => v.id }
}

output "transit_gateway_peering_arns" {
 description = "Map of Transit Gateway peering key => peering ARN."
 value = { for k, v in aws_networkmanager_transit_gateway_peering.this: k => v.arn }
}

output "transit_gateway_peering_edge_locations" {
 description = "Map of Transit Gateway peering key => the core network edge Region AWS computed for the peering (read-only; there is no edge-location input on this resource)."
 value = { for k, v in aws_networkmanager_transit_gateway_peering.this: k => v.edge_location }
}

output "transit_gateway_route_table_attachment_ids" {
 description = "Map of Transit Gateway route table attachment key => attachment id."
 value = { for k, v in aws_networkmanager_transit_gateway_route_table_attachment.this: k => v.id }
}

output "transit_gateway_route_table_attachment_arns" {
 description = "Map of Transit Gateway route table attachment key => attachment ARN."
 value = { for k, v in aws_networkmanager_transit_gateway_route_table_attachment.this: k => v.arn }
}

###############################################################################
# Customer gateway associations / prefix list associations / routing policy
# labels / attachment accepters (metadata-only resources — ids/arns not
# exposed by the AWS API beyond the keys used to create them)
###############################################################################

output "customer_gateway_association_keys" {
 description = "Set of customer gateway association keys successfully created."
 value = keys(aws_networkmanager_customer_gateway_association.this)
}

output "prefix_list_association_keys" {
 description = "Set of prefix list association keys successfully created."
 value = keys(aws_networkmanager_prefix_list_association.this)
}

output "attachment_routing_policy_label_keys" {
 description = "Set of attachment routing policy label keys successfully applied."
 value = keys(aws_networkmanager_attachment_routing_policy_label.this)
}

output "attachment_accepter_states" {
 description = "Map of attachment accepter key => resulting attachment state (e.g. AVAILABLE) after acceptance."
 value = { for k, v in aws_networkmanager_attachment_accepter.this: k => v.state }
}

###############################################################################
# Tags
###############################################################################

output "tags_all" {
 description = "All tags on the global network, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_networkmanager_global_network.this.tags_all
}
