policytest {
  targets = ["resource_gateway.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "aws_vpclattice_resource_gateway" "module_defaults" {
  attrs = {
    security_group_ids = ["sg-0123456789abcdef0"]
    tags               = { Name = "resgw-ldo-euw2-prd-001" }
  }
}

resource "aws_vpclattice_resource_configuration" "module_defaults" {
  attrs = {
    type        = "SINGLE"
    port_ranges = ["443"]
  }
}

resource "aws_vpclattice_resource_gateway" "no_security_groups" {
  expect_failure = true
  attrs = {
    security_group_ids = []
    tags               = { Name = "resgw-ldo-euw2-prd-001" }
  }
}

resource "aws_vpclattice_resource_gateway" "security_groups_null" {
  expect_failure = true
  attrs = {
    security_group_ids = null
    tags               = { Name = "resgw-ldo-euw2-prd-001" }
  }
}

resource "aws_vpclattice_resource_gateway" "no_tags" {
  expect_failure = true
  attrs = {
    security_group_ids = ["sg-0123456789abcdef0"]
    tags               = null
  }
}

resource "aws_vpclattice_resource_gateway" "no_name_among_the_tags" {
  expect_failure = true
  attrs = {
    security_group_ids = ["sg-0123456789abcdef0"]
    tags               = { Environment = "prd" }
  }
}

resource "aws_vpclattice_resource_gateway" "empty_name" {
  expect_failure = true
  attrs = {
    security_group_ids = ["sg-0123456789abcdef0"]
    tags               = { Name = "" }
  }
}

# The module sends no ports with an ARN.
resource "aws_vpclattice_resource_configuration" "database" {
  attrs = {
    type        = "ARN"
    port_ranges = null
  }
}

resource "aws_vpclattice_resource_configuration" "group" {
  attrs = {
    type        = "GROUP"
    port_ranges = ["443", "8000-8010"]
  }
}

resource "aws_vpclattice_resource_configuration" "no_ports" {
  expect_failure = true
  attrs = {
    type        = "GROUP"
    port_ranges = []
  }
}

resource "aws_vpclattice_resource_configuration" "ports_null" {
  expect_failure = true
  attrs = {
    type        = "GROUP"
    port_ranges = null
  }
}

resource "aws_vpclattice_resource_configuration" "every_port" {
  expect_failure = true
  attrs = {
    type        = "SINGLE"
    port_ranges = ["1-65535"]
  }
}
