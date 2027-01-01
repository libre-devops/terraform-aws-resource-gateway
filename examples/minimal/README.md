<!--
  Header for the minimal example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Minimal example

**Nothing in it is billed by the hour.** A resource gateway is charged
[for each GB that goes through it](https://aws.amazon.com/vpc/lattice/pricing/), and nothing calls this one. A consumer's
endpoint would be [billed by the hour](https://aws.amazon.com/privatelink/pricing/).

The smallest useful call to this module: one gateway in two private subnets, and one resource configuration for
a private address of the VPC on TCP 443. Nothing answers at the address. The VPC and the security group are
there to put the gateway in and to say what it reaches. The environment comes from the Terraform workspace
(`terraform.workspace`), not a variable. Run it with `just e2e minimal`, which applies the stack then always
destroys it.

The plan warns that the VPC has no flow log, which a test VPC can do without.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.71.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.71.0, < 7.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_resource_gateway"></a> [resource\_gateway](#module\_resource\_gateway) | ../../ | n/a |
| <a name="module_security_group"></a> [security\_group](#module\_security\_group) | libre-devops/security-group/aws | ~> 6.0 |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.0, >= 6.0.1 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cidr_block"></a> [cidr\_block](#input\_cidr\_block) | IPv4 range of the VPC. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_configuration_ids"></a> [configuration\_ids](#output\_configuration\_ids) | Map of resource configuration name to id. |
| <a name="output_gateway_ids"></a> [gateway\_ids](#output\_gateway\_ids) | Map of resource gateway name to id. |
| <a name="output_gateway_statuses"></a> [gateway\_statuses](#output\_gateway\_statuses) | Map of resource gateway name to its status. |
<!-- END_TF_DOCS -->
