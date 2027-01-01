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

  vpc_name = "vpc-${var.short}-${var.loc}-${terraform.workspace}-001"

  # AWS refuses a name that begins sg-, rgw- or rcfg-, so these begin secgrp-, resgw- and rescfg-.
  group_name         = "secgrp-${var.short}-${var.loc}-${terraform.workspace}-001"
  gateway_name       = "resgw-${var.short}-${var.loc}-${terraform.workspace}-min-001"
  configuration_name = "rescfg-${var.short}-${var.loc}-${terraform.workspace}-min-001"
}

module "vpc" {
  source  = "libre-devops/vpc/aws"
  version = "~> 6.0, >= 6.0.1"

  vpcs = {
    (local.vpc_name) = {
      cidr_block = var.cidr_block

      subnets = {
        "private-a" = { cidr_block = cidrsubnet(var.cidr_block, 8, 0), availability_zone = data.aws_availability_zones.available.names[0] }
        "private-b" = { cidr_block = cidrsubnet(var.cidr_block, 8, 1), availability_zone = data.aws_availability_zones.available.names[1] }
      }
    }
  }
}

# The gateway's own group: what it lets out is what the gateway reaches.
module "security_group" {
  source  = "libre-devops/security-group/aws"
  version = "~> 6.0"

  security_groups = {
    (local.group_name) = {
      vpc_id      = module.vpc.ids[local.vpc_name]
      description = "Resource gateway"

      egress = {
        https = { cidr_ipv4 = module.vpc.cidr_blocks[local.vpc_name], port = 443, description = "HTTPS to the VPC" }
      }
    }
  }
}

# Minimal call: one gateway in two zones, and one private address of its VPC on one port. The environment
# comes from the Terraform workspace (terraform.workspace), not a variable.
module "resource_gateway" {
  source = "../../"

  resource_gateways = {
    (local.gateway_name) = {
      vpc_id             = module.vpc.ids[local.vpc_name]
      subnet_ids         = [for name in ["private-a", "private-b"] : module.vpc.subnet_ids["${local.vpc_name}/${name}"]]
      security_group_ids = [module.security_group.ids[local.group_name]]
    }
  }

  resource_configurations = {
    (local.configuration_name) = {
      resource_gateway = local.gateway_name
      ip_address       = cidrhost(module.vpc.subnet_cidr_blocks["${local.vpc_name}/private-a"], 10)
      port_ranges      = ["443"]
    }
  }
}
