<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform AWS Resource Gateway

Resource gateways and resource configurations keyed by name: one private address, name or database for other VPCs and accounts, with no load balancer.

[![CI](https://github.com/libre-devops/terraform-aws-resource-gateway/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-aws-resource-gateway/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-aws-resource-gateway?sort=semver&label=release)](https://github.com/libre-devops/terraform-aws-resource-gateway/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-aws-resource-gateway)](./LICENSE)

---

## Overview

A `resource_gateways` entry is [the way in to a VPC](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-gateway.html)
for consumers in other VPCs and accounts. A `resource_configurations` entry names
[one thing they reach through it](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-configuration.html)
and its ports. The consumer makes [a VPC endpoint of type `Resource`](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-resources.html)
in its own subnets, for example with [terraform-aws-vpc-endpoint](https://github.com/libre-devops/terraform-aws-vpc-endpoint).

| Setting | Default | Why |
|---------|---------|-----|
| `port_ranges` | required | Which ports a resource answers on is for you to say, and nothing else gets through. Not for `arn`, where AWS manages what is behind it. |
| `security_group_ids` | required | Its [egress rules](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-gateway.html#resource-gateway-security-groups) decide what the gateway reaches. |
| `allow_association_to_shareable_service_network` | false, as in AWS | An account you share with [cannot pass the resource on](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-configuration.html#resource-configuration-service-network-association) through a service network of its own. |
| `protocol` | `TCP`, and `TCP_UDP` for `cidr_ranges` | AWS carries [no other protocol](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-configuration.html#resource-configuration-protocol). UDP is for DNS only. |
| `dns_ip_address_type` | `IPV4` | The kind of address a `domain_name` is looked up for. `IPV6` is the other. |
| `ipv4_addresses_per_eni` | left to AWS, [which picks 16](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-gateway.html#ipv4-address-type-per-eni) | Enough for most. Each address carries [up to 55,000 connections](https://docs.aws.amazon.com/vpc-lattice/latest/ug/resource-gateway.html) at once to one destination. |
| `resource_config_dns_resolution` | left to AWS, [which picks `PUBLIC`](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-gateway.html#resource-config-dns-resolution) | `IN_VPC` is for a name in a private hosted zone or on a DNS server of your own. |
| `ip_address_type` | left to AWS | It has to fit the subnets and the resources. |

Each default can be changed for an entry. The module warns at plan when a gateway has one subnet, when a
configuration opens every port, and when one can go in a service network that is shared.

The outputs are maps keyed by name: `gateway_ids`, `gateway_arns`, `gateway_statuses`, `configuration_ids`,
`configuration_arns` and `domain_verification_arns`. `resource_gateways` and `resource_configurations` hold
the full resources.

### An address at the far side of a VPN

The resource does not have to be in the gateway's VPC. It can be
[in an on-premises environment](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-resources.html)
that the VPC reaches over Site-to-Site VPN or AWS Direct Connect: a service in a data centre, or a private
endpoint in Azure. The consumers get an address in their own subnets, and need no transit gateway, no
peering and no route to the far network.

- `ip_address` takes [a private address only](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-configuration.html#resource-definition):
  10.0.0.0/8, 100.64.0.0/10, 172.16.0.0/12 or 192.168.0.0/16. An IPv6 address has to be one of the VPC.
- The route tables of the gateway's subnets need the route to the far network, and the far network the route
  back to those subnets.
- The resource sees [the gateway's addresses](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-gateway.html)
  as the caller, never the consumer's. A firewall at the far side opens for the gateway's subnets.
- [Only TCP](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-resources.html#resource-endpoint-considerations)
  is carried, and only the consumer can open a connection. One that is idle for
  [350 seconds](https://docs.aws.amazon.com/vpc-lattice/latest/ug/quotas.html) is closed.
- The gateway has to be made by the account that owns the VPC. In a subnet that is shared with your account,
  AWS [refuses an address outside the shared subnets](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-gateway.html#resource-gateway-considerations).

### Targets

| Input | What it is |
|-------|------------|
| `ip_address` | One private address. |
| `domain_name` | A name the gateway looks up. One that leads to an address outside the VPC needs [a NAT gateway in the VPC](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-configuration.html#resource-definition). |
| `arn` | An [Amazon RDS](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-resources.html#resource-endpoint-considerations) database that is not publicly accessible, on a gateway without `IN_VPC`. |
| `cidr_ranges` | Up to 10 ranges, on a gateway with `IN_VPC`. The consumer needs an endpoint of type [`Tunnel`](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-cidr-ranges.html) and sends its traffic in GENEVE. |

`type = "GROUP"` makes a group, and a configuration with `resource_configuration_group` is a child of it. A
group is [shared as one](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-configuration.html#resource-configuration-types),
and a child that is added later is there at once for everybody who has the group. Only the group takes a gateway.

### Sharing with another account

A consumer in the same account [needs no share](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-configuration.html#sharing-resource-configuration-ram).
For another account, put the ARN from `configuration_arns` in an AWS RAM resource share. Inside an organisation
with sharing turned on the account has it straight away, and any other account
[accepts an invitation](https://docs.aws.amazon.com/vpc-lattice/latest/ug/sharing.html) first.

AWS RAM [writes the resource policy](https://docs.aws.amazon.com/ram/latest/userguide/getting-started-terms-and-concepts.html#term-resource-based-policy)
of what it shares, so `resource_policies` stays empty. It is for a policy of your own without AWS RAM.

### The name consumers call

An endpoint has [a DNS name made by AWS](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-resources.html#resource-endpoint-dns),
which is not the one on the resource's certificate. `custom_domain_name` adds the resource's own name, and a
consumer with private DNS on gets it in its VPC. Unless the consumer asks for more, that is
[only for a verified domain](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-configuration.html#custom-domain-name-resource-consumers),
which is what `domain_verification_id` says. For a name that is not yours to verify, such as one of Azure's, the
consumer names it in its endpoint:

```hcl
private_dns_enabled = true
dns_options = {
  private_dns_preference        = "SPECIFIED_DOMAINS_ONLY"
  private_dns_specified_domains = ["app.example.com"]
}
```

The children of a group get no such record: that takes
[a group domain](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-configuration.html#custom-domain-name-resource-providers),
which the provider has [no argument for](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpclattice_resource_configuration).

### Zones, names and changes

- An endpoint needs [at least one Availability Zone in common](https://docs.aws.amazon.com/vpc/latest/privatelink/resource-gateway.html#resource-gateway-considerations)
  with the gateway, so give the gateway as many as its consumers use. [A few zones](https://docs.aws.amazon.com/vpc-lattice/latest/ug/quotas.html),
  such as `use1-az3` and `euw1-az4`, cannot have either.
- AWS refuses a gateway whose name begins [`rgw-`](https://docs.aws.amazon.com/vpc-lattice/latest/APIReference/API_CreateResourceGateway.html)
  and a configuration whose name begins [`rcfg-`](https://docs.aws.amazon.com/vpc-lattice/latest/APIReference/API_CreateResourceConfiguration.html).
- A gateway's name can be used once in an account and Region. A second gateway with the same name is refused
  with `ConflictException: RESOURCE_GATEWAY with name ... already exists`, whichever VPC it is in.
- Only the security groups and the tags of a gateway change in place. A change of its subnets, its
  `ipv4_addresses_per_eni` or any other setting makes a new gateway, with new configurations on it.
- An `ip_address`, `cidr_ranges` and `port_ranges` change in place. A change of `domain_name`, `arn` or
  `custom_domain_name` makes a new configuration. Its ARN is new, so its consumers need new endpoints.

### Quotas and cost

A gateway has no hourly charge: it is [billed for each GB](https://aws.amazon.com/vpc/lattice/pricing/) that goes
through it. The consumer's endpoint is [billed by the hour and for each GB](https://aws.amazon.com/privatelink/pricing/).
The [default quotas](https://docs.aws.amazon.com/vpc-lattice/latest/ug/quotas.html) are 500 gateways in a VPC, 2,000
configurations in a Region and 60 children in a group. All can be raised.

### Not in this module

- The VPC and the security groups: [terraform-aws-vpc](https://github.com/libre-devops/terraform-aws-vpc) and
  [terraform-aws-security-group](https://github.com/libre-devops/terraform-aws-security-group).
- The VPN: [terraform-aws-vpn-connection](https://github.com/libre-devops/terraform-aws-vpn-connection).
- The consumer's endpoint: [terraform-aws-vpc-endpoint](https://github.com/libre-devops/terraform-aws-vpc-endpoint).
- The AWS RAM share, domain verifications, service networks and access logs.

## Azure equivalent

| Azure | AWS | Notes |
|-------|-----|-------|
| [Private Link service Direct Connect](https://learn.microsoft.com/azure/private-link/configure-private-link-service-direct-connect) (public preview) | Resource gateway and resource configuration | Both publish a private address with no load balancer. |
| Private Link service | Endpoint service (AWS PrivateLink) | Not in this module. See [terraform-aws-vpc-endpoint-service](https://github.com/libre-devops/terraform-aws-vpc-endpoint-service). |
| Private endpoint | VPC endpoint of type `Resource` | Not in this module. See [terraform-aws-vpc-endpoint](https://github.com/libre-devops/terraform-aws-vpc-endpoint). |
| Private endpoint to Azure SQL Database | Resource configuration for an Amazon RDS database | `arn`. |
| None | Group and child configurations | `type = "GROUP"` and `resource_configuration_group`. |

Libre DevOps Azure module: [terraform-azurerm-private-link-service](https://github.com/libre-devops/terraform-azurerm-private-link-service).

## Usage

```hcl
module "resource_gateway" {
  source  = "libre-devops/resource-gateway/aws"
  version = "~> 6.0"

  tags = module.tags.tags

  resource_gateways = {
    "resgw-ldo-euw2-prd-001" = {
      vpc_id             = module.vpc.ids[local.vpc_name]
      subnet_ids         = module.vpc.subnet_ids_by_route_table["${local.vpc_name}/private"]
      security_group_ids = [module.security_group.ids[local.group_name]]
    }
  }

  resource_configurations = {
    # A private endpoint in Azure, over the VPN.
    "rescfg-ldo-euw2-prd-azure" = {
      resource_gateway = "resgw-ldo-euw2-prd-001"
      ip_address       = "10.20.0.4"
      port_ranges      = ["443"]
    }
  }
}
```

`module.resource_gateway.configuration_arns["rescfg-ldo-euw2-prd-azure"]` is what
[`libre-devops/vpc-endpoint/aws`](https://registry.terraform.io/modules/libre-devops/vpc-endpoint/aws) takes as
`resource_configuration_arn`, with `vpc_endpoint_type = "Resource"`.

## Examples

- [`examples/minimal`](./examples/minimal) - one gateway and one private address of its VPC.
- [`examples/complete`](./examples/complete) - a provider VPC and a consumer VPC: an address at the far side of a
  VPN with an endpoint to it, and a group with a child.

The complete example is billed by the hour for its endpoint while it exists.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the gateways and configurations this module manages. In an HCP Terraform or Terraform Enterprise policy set
they check every plan, whichever module or resource block a gateway comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `resource_gateway_has_security_groups` | `aws_vpclattice_resource_gateway` | Set `security_group_ids`. It finds an empty list, not a gateway that leaves the groups out: those are not known until AWS has answered. |
| `resource_gateway_has_a_name_tag` | `aws_vpclattice_resource_gateway` | Set a `Name` tag. |
| `resource_configuration_names_its_ports` | `aws_vpclattice_resource_configuration` | Set `port_ranges` to something other than every port. Not for type `ARN`. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-aws` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy
recipes mirror the action; `just e2e` applies an example then always destroys it, defaulting to
`minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
