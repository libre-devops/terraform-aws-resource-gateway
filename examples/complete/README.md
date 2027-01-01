<!--
  Header for the complete example README. Edit this file, then run `just docs`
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

# Complete example

**Billed while it exists:** the consumer's endpoint is charged
[by the hour](https://aws.amazon.com/privatelink/pricing/). The gateway is charged
[for each GB that goes through it](https://aws.amazon.com/vpc/lattice/pricing/), and nothing here sends any.

A provider's VPC and a consumer's VPC in one account, with no peering, no transit gateway and no route between
them. The environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run it with
`just e2e complete`, which applies the stack then always destroys it.

| Configuration | What it is |
|---------------|------------|
| `rescfg-...-azure` | A single address outside the range of both VPCs. It stands for a private endpoint in Azure at the far side of a VPN that ends in the provider's VPC. The consumer's endpoint leads to it. |
| `rescfg-...-apps` | A group, which is shared as one. |
| `rescfg-...-app-001` | A child of the group: a domain name, which the gateway looks up with the DNS of its VPC. |

There is no VPN here, so nothing answers at the address.
[terraform-aws-vpn-connection](https://github.com/libre-devops/terraform-aws-vpn-connection) makes one, and the route
tables of the gateway's subnets then need its routes. The name is `example.com`, which a real gateway would need a
NAT gateway to reach.

In a real stack the consumer is often another account. Its half is the same `vpc_endpoint` call, once the
configuration is shared through AWS RAM.

The plan warns that the VPCs have no flow logs, which a test VPC can do without.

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
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/aws | ~> 6.0 |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | libre-devops/vpc/aws | ~> 6.0, >= 6.0.1 |
| <a name="module_vpc_endpoint"></a> [vpc\_endpoint](#module\_vpc\_endpoint) | libre-devops/vpc-endpoint/aws | ~> 6.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_availability_zones.available](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones) | data source |
| [aws_vpc_endpoint_associations.azure](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/vpc_endpoint_associations) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_consumer_cidr_block"></a> [consumer\_cidr\_block](#input\_consumer\_cidr\_block) | IPv4 range of the consumer's VPC. | `string` | `"10.1.0.0/16"` | no |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_private_endpoint_ip_address"></a> [private\_endpoint\_ip\_address](#input\_private\_endpoint\_ip\_address) | Private address at the far side of the VPN. Outside the range of both VPCs. | `string` | `"10.20.0.4"` | no |
| <a name="input_provider_cidr_block"></a> [provider\_cidr\_block](#input\_provider\_cidr\_block) | IPv4 range of the VPC the resource gateway is in. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_configuration_arns"></a> [configuration\_arns](#output\_configuration\_arns) | Map of resource configuration name to ARN. Sensitive, because an ARN has the account id in it. |
| <a name="output_configuration_ids"></a> [configuration\_ids](#output\_configuration\_ids) | Map of resource configuration name to id. |
| <a name="output_endpoint_dns_names"></a> [endpoint\_dns\_names](#output\_endpoint\_dns\_names) | DNS names that reach the private endpoint from the consumer VPC. |
| <a name="output_gateway_ids"></a> [gateway\_ids](#output\_gateway\_ids) | Map of resource gateway name to id. |
| <a name="output_gateway_statuses"></a> [gateway\_statuses](#output\_gateway\_statuses) | Map of resource gateway name to its status. |
<!-- END_TF_DOCS -->
