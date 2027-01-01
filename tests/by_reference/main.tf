# A caller of the module whose references are not known until apply: the VPC, the subnets, the security
# group, another gateway with a group on it, and each target are made in the same run. The aws provider is
# declared here so that the mocked one is passed down.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

resource "aws_vpc" "this" {
  cidr_block = "10.0.0.0/16"
}

resource "aws_subnet" "this" {
  for_each = { a = "10.0.0.0/24", b = "10.0.1.0/24" }

  vpc_id     = aws_vpc.this.id
  cidr_block = each.value
}

resource "aws_security_group" "this" {
  vpc_id      = aws_vpc.this.id
  description = "Lets HTTPS out"
}

resource "aws_network_interface" "this" {
  subnet_id = aws_subnet.this["a"].id
}

resource "aws_lb" "this" {
  name                       = "app"
  internal                   = true
  drop_invalid_header_fields = true
  subnets                    = [for subnet in values(aws_subnet.this) : subnet.id]
}

resource "aws_db_instance" "this" {
  identifier        = "app"
  instance_class    = "db.t4g.micro"
  storage_encrypted = true
}

resource "aws_vpclattice_resource_gateway" "this" {
  name       = "made-elsewhere"
  vpc_id     = aws_vpc.this.id
  subnet_ids = [aws_subnet.this["a"].id]
}

resource "aws_vpclattice_resource_configuration" "this" {
  name                        = "made-elsewhere"
  type                        = "GROUP"
  protocol                    = "TCP"
  resource_gateway_identifier = aws_vpclattice_resource_gateway.this.id
}

module "resource_gateway" {
  source = "../../"

  resource_gateways = {
    "resgw-ldo-euw2-tst-001" = {
      vpc_id             = aws_vpc.this.id
      subnet_ids         = [for subnet in values(aws_subnet.this) : subnet.id]
      security_group_ids = [aws_security_group.this.id]
    }
  }

  resource_configurations = {
    "rescfg-ldo-euw2-tst-address" = {
      resource_gateway = "resgw-ldo-euw2-tst-001"
      ip_address       = aws_network_interface.this.private_ip
      port_ranges      = ["443"]
    }
    "rescfg-ldo-euw2-tst-name" = {
      resource_gateway_identifier = aws_vpclattice_resource_gateway.this.id
      domain_name                 = aws_lb.this.dns_name
      port_ranges                 = ["443"]
    }
    "rescfg-ldo-euw2-tst-database" = {
      resource_gateway = "resgw-ldo-euw2-tst-001"
      arn              = aws_db_instance.this.arn
    }
    "rescfg-ldo-euw2-tst-child" = {
      resource_configuration_group_id = aws_vpclattice_resource_configuration.this.id
      domain_name                     = aws_lb.this.dns_name
      port_ranges                     = ["443"]
    }
  }

  resource_policies = {
    consumer = {
      resource_arn = aws_vpclattice_resource_configuration.this.arn
      policy       = jsonencode({ Statement = [{ Effect = "Allow", Principal = { AWS = "444455556666" }, Action = "vpc-lattice:GetResourceConfiguration", Resource = aws_vpclattice_resource_configuration.this.arn }] })
    }
  }
}

output "resource_configurations" {
  description = "The module's resource_configurations output."
  value       = module.resource_gateway.resource_configurations
}

output "resource_gateways" {
  description = "The module's resource_gateways output."
  value       = module.resource_gateway.resource_gateways
}
