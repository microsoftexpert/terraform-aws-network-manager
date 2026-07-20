terraform {
 required_version = ">= 1.12.0"

 required_providers {
 aws = {
 source = "hashicorp/aws"
 version = ">= 6.0, < 7.0"
 }
 }
}

###############################################################################
# Region / provider wiring (read before use)
#
# Network Manager / Cloud WAN is AWS's global-scale backbone service: the
# global_network and core_network are account-wide, multi-Region constructs,
# but every Terraform API call in THIS module (CreateGlobalNetwork,
# CreateCoreNetwork, CreateSite,...) is a control-plane call made from the
# single inherited `aws` provider's Region. This module does NOT declare a
# `region` variable (region model) — the core network's actual edge
# locations (the Regions where it operates) are defined INSIDE the
# `core_network_policy_document` JSON (`core-network-configuration.edge-
# locations`), not by the provider's Region. A core network with edges in
# us-east-1, us-west-2, and eu-west-1 can be entirely managed from a single
# `aws` provider block pointed at any Region — Cloud WAN is not a per-Region
# resource the way a VPC or Transit Gateway is.
#
# vpc_attachments, connect_attachments, etc. that live in a DIFFERENT Region
# than this module's provider still need their referenced VPC/subnet ARNs to
# come from a `terraform-aws-vpc` call made against a provider pointed at that
# Region — pass `providers = { aws = aws.<region_alias> }` on that VPC module
# call, and simply pass the resulting ARNs into this module's variables. Only
# the *referenced* ARNs cross Regions; this module's own resources are all
# created via the one inherited provider.
#
# Provider credentials, default_tags and assume_role all live in the caller's
# provider block — never in this module.
###############################################################################
