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
