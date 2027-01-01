# The zones of the region that every account has: Local Zones, which are opted in to, are left out. So are
# the zones that have no VPC Lattice, which is what a resource gateway is part of.
data "aws_availability_zones" "available" {
  state            = "available"
  exclude_zone_ids = ["use1-az3", "euw1-az4"]

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  provider_vpc_name = "vpc-${var.short}-${var.loc}-${terraform.workspace}-provider"
  consumer_vpc_name = "vpc-${var.short}-${var.loc}-${terraform.workspace}-consumer"

  # AWS refuses a name that begins sg-, rgw- or rcfg-, so these begin secgrp-, resgw- and rescfg-.
  gateway_group_name  = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-gateway"
  endpoint_group_name = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-endpoint"
  gateway_name        = "resgw-${var.short}-${var.loc}-${terraform.workspace}-001"
  azure_name          = "rescfg-${var.short}-${var.loc}-${terraform.workspace}-azure"
  apps_name           = "rescfg-${var.short}-${var.loc}-${terraform.workspace}-apps"
  app_name            = "rescfg-${var.short}-${var.loc}-${terraform.workspace}-app-001"

  endpoint_name = "vpce-${var.short}-${var.loc}-${terraform.workspace}-azure"
}

module "tags" {
  source  = "libre-devops/tags/aws"
  version = "~> 6.0"

  environment = "prd"
  cost_centre = "1888/67"
  owner       = "platform@example.com"

  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo

  additional_tags = {
    Application = "terraform-aws-resource-gateway"
    ManagedBy   = "Terraform"
  }
}

# The provider's VPC is the one a VPN or AWS Direct Connect would end in. The consumer's has no way to it:
# no peering, no transit gateway and no route.
module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.0, >= 6.0.1"

  region = local.region
  tags   = module.tags.tags

  vpcs = {
    for name, cidr_block in { (local.provider_vpc_name) = var.provider_cidr_block, (local.consumer_vpc_name) = var.consumer_cidr_block } : name => {
      cidr_block                                        = cidr_block

      # The same two zones in both, because an endpoint needs a zone in common with the gateway.
      subnets = {
        "private-a" = { cidr_block = cidrsubnet(cidr_block, 8, 0), availability_zone = data.aws_availability_zones.available.names[0] }
        "private-b" = { cidr_block = cidrsubnet(cidr_block, 8, 1), availability_zone = data.aws_availability_zones.available.names[1] }
      }
    }
  }
}

module "security_group" {
  source  = "libre-devops/security-group/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  security_groups = {
    # What the gateway reaches: the one address at the far side, and the applications in its own VPC.
    (local.gateway_group_name) = {
      vpc_id      = module.vpc.ids[local.provider_vpc_name]
      description = "Resource gateway"

      egress = {
        azure = { cidr_ipv4 = "${var.private_endpoint_ip_address}/32", port = 443, description = "HTTPS to the private endpoint in Azure" }
        apps  = { cidr_ipv4 = module.vpc.cidr_blocks[local.provider_vpc_name], port = 443, description = "HTTPS to the applications" }
      }
    }

    # Who reaches the endpoint.
    (local.endpoint_group_name) = {
      vpc_id      = module.vpc.ids[local.consumer_vpc_name]
      description = "Resource endpoint"

      ingress = {
        https = { cidr_ipv4 = module.vpc.cidr_blocks[local.consumer_vpc_name], port = 443, description = "HTTPS from the consumer VPC" }
      }
    }
  }
}

# Complete call: one gateway with a single configuration, a group and a child of the group.
module "resource_gateway" {
  source = "../../"

  region = local.region
  tags   = module.tags.tags

  resource_gateways = {
    (local.gateway_name) = {
      vpc_id             = module.vpc.ids[local.provider_vpc_name]
      subnet_ids         = [for name in ["private-a", "private-b"] : module.vpc.subnet_ids["${local.provider_vpc_name}/${name}"]]
      security_group_ids = [module.security_group.ids[local.gateway_group_name]]

      ip_address_type        = "IPV4"
      ipv4_addresses_per_eni = 4

      # Names are looked up where the VPC looks them up, private hosted zones included.
      resource_config_dns_resolution = "IN_VPC"

      tags     = { Purpose = "Private access" }
      timeouts = { create = "20m" }
    }
  }

  resource_configurations = {
    # Stands for a private endpoint in Azure, at the far side of a VPN that ends in the provider's VPC.
    (local.azure_name) = {
      resource_gateway = local.gateway_name
      ip_address       = var.private_endpoint_ip_address
      port_ranges      = ["443"]
      tags             = { Location = "Azure" }
    }

    # A group is shared as one, and a consumer of it gets every child, now and later.
    (local.apps_name) = {
      resource_gateway = local.gateway_name
      type             = "GROUP"
      port_ranges      = ["443"]
    }

    (local.app_name) = {
      resource_configuration_group = local.apps_name
      domain_name                  = "example.com"
      port_ranges                  = ["443"]
    }
  }
}

# The consumer's side. In another account it is the same call, once AWS RAM has shared the configuration.
module "vpc_endpoint" {
  source  = "libre-devops/vpc-endpoint/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  vpc_endpoints = {
    (local.endpoint_name) = {
      vpc_id                     = module.vpc.ids[local.consumer_vpc_name]
      vpc_endpoint_type          = "Resource"
      resource_configuration_arn = module.resource_gateway.configuration_arns[local.azure_name]
      subnet_ids                 = [for name in ["private-a", "private-b"] : module.vpc.subnet_ids["${local.consumer_vpc_name}/${name}"]]
      security_group_ids         = [module.security_group.ids[local.endpoint_group_name]]
    }
  }
}

# The DNS names of a resource endpoint are on its association with the configuration.
data "aws_vpc_endpoint_associations" "azure" {
  region          = local.region
  vpc_endpoint_id = module.vpc_endpoint.ids[local.endpoint_name]
}
