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
