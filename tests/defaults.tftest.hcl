# Plan-time tests for the module. The aws provider is mocked, so no credentials and no cloud calls
# are needed:
#   terraform init -backend=false && terraform test

mock_provider "aws" {
  # Ids and ARNs in the right format, for what is taken by reference.
  mock_resource "aws_vpc" {
    defaults = {
      id = "vpc-0123456789abcdef0"
    }
  }

  mock_resource "aws_subnet" {
    defaults = {
      id = "subnet-0123456789abcdef0"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id = "sg-0123456789abcdef0"
    }
  }

  mock_resource "aws_network_interface" {
    defaults = {
      private_ip = "10.0.0.10"
    }
  }

  mock_resource "aws_lb" {
    defaults = {
      dns_name = "internal-app-0123456789.eu-west-2.elb.amazonaws.com"
    }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      arn = "arn:aws:rds:eu-west-2:111122223333:db:app"
    }
  }

  mock_resource "aws_vpclattice_resource_gateway" {
    defaults = {
      arn    = "arn:aws:vpc-lattice:eu-west-2:111122223333:resourcegateway/rgw-0123456789abcdef0"
      id     = "rgw-0123456789abcdef0"
      status = "ACTIVE"
    }
  }

  mock_resource "aws_vpclattice_resource_configuration" {
    defaults = {
      arn                     = "arn:aws:vpc-lattice:eu-west-2:111122223333:resourceconfiguration/rcfg-0123456789abcdef0"
      domain_verification_arn = "arn:aws:vpc-lattice:eu-west-2:111122223333:domainverification/dv-0123456789abcdef0"
      id                      = "rcfg-0123456789abcdef0"
    }
  }
}

variables {
  resource_gateways = {
    "resgw-ldo-euw2-tst-001" = {
      vpc_id             = "vpc-0123456789abcdef0"
      subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      security_group_ids = ["sg-0123456789abcdef0"]
    }
  }

  resource_configurations = {
    "rescfg-ldo-euw2-tst-001" = {
      resource_gateway = "resgw-ldo-euw2-tst-001"
      ip_address       = "10.20.0.4"
      port_ranges      = ["443"]
    }
  }
}

# What the module builds from the required inputs only.
run "secure_defaults" {
  command = plan

  assert {
    condition     = aws_vpclattice_resource_gateway.this["resgw-ldo-euw2-tst-001"].vpc_id == "vpc-0123456789abcdef0" && aws_vpclattice_resource_gateway.this["resgw-ldo-euw2-tst-001"].subnet_ids == toset(["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]) && aws_vpclattice_resource_gateway.this["resgw-ldo-euw2-tst-001"].security_group_ids == toset(["sg-0123456789abcdef0"])
    error_message = "The gateway should be in the VPC and subnets it was given, behind the security group it was given."
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["resgw-ldo-euw2-tst-001"].name == "resgw-ldo-euw2-tst-001" && aws_vpclattice_resource_gateway.this["resgw-ldo-euw2-tst-001"].tags == tomap({ Name = "resgw-ldo-euw2-tst-001" })
    error_message = "The key should be the gateway's name and its Name tag."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].name == "rescfg-ldo-euw2-tst-001" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].tags == tomap({ Name = "rescfg-ldo-euw2-tst-001" })
    error_message = "The key should be the configuration's name and its Name tag."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].type == "SINGLE" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].protocol == "TCP" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].port_ranges == toset(["443"])
    error_message = "An address should be a single configuration for TCP, on the ports it was given."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_configuration_definition[0].ip_resource[0].ip_address == "10.20.0.4" && length(aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_configuration_definition[0].dns_resource) == 0
    error_message = "The target should be the address and nothing else."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].allow_association_to_shareable_service_network == false
    error_message = "A configuration should be closed to service networks that can be shared."
  }

  assert {
    condition     = length(aws_vpclattice_resource_policy.this) == 0
    error_message = "No resource policy should be made unless one is given."
  }
}

# Applied with the mocked provider, which gives the gateway and the configuration their ids.
run "outputs_are_keyed_by_name" {
  command = apply

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_gateway_identifier == "rgw-0123456789abcdef0"
    error_message = "The configuration should be on the gateway it names."
  }

  assert {
    condition     = output.gateway_ids["resgw-ldo-euw2-tst-001"] == "rgw-0123456789abcdef0" && endswith(output.gateway_arns["resgw-ldo-euw2-tst-001"], "resourcegateway/rgw-0123456789abcdef0") && output.gateway_statuses["resgw-ldo-euw2-tst-001"] == "ACTIVE"
    error_message = "The gateway outputs should be keyed by the gateway's name."
  }

  assert {
    condition     = output.configuration_ids["rescfg-ldo-euw2-tst-001"] == "rcfg-0123456789abcdef0" && endswith(output.configuration_arns["rescfg-ldo-euw2-tst-001"], "resourceconfiguration/rcfg-0123456789abcdef0")
    error_message = "The configuration outputs should be keyed by the configuration's name."
  }
}

run "region_tags_and_timeouts_pass_through" {
  command = plan

  variables {
    region = "eu-west-1"
    tags   = { Environment = "tst", Owner = "platform" }
    resource_gateways = {
      "resgw-ldo-euw1-tst-001" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        tags               = { Owner = "network" }
        timeouts           = { create = "31m", update = "32m", delete = "33m" }
      }
    }
    resource_configurations = {
      "rescfg-ldo-euw1-tst-001" = {
        resource_gateway = "resgw-ldo-euw1-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
        tags             = { Owner = "data" }
        timeouts         = { create = "11m", update = "12m", delete = "13m" }
      }
    }
    resource_policies = {
      consumer = {
        resource_arn = "arn:aws:vpc-lattice:eu-west-1:111122223333:resourceconfiguration/rcfg-0123456789abcdef1"
        policy       = "{\"Statement\":[]}"
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["resgw-ldo-euw1-tst-001"].region == "eu-west-1" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw1-tst-001"].region == "eu-west-1" && aws_vpclattice_resource_policy.this["consumer"].region == "eu-west-1"
    error_message = "Everything should be in the region that was given."
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["resgw-ldo-euw1-tst-001"].tags == tomap({ Environment = "tst", Name = "resgw-ldo-euw1-tst-001", Owner = "network" }) && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw1-tst-001"].tags == tomap({ Environment = "tst", Name = "rescfg-ldo-euw1-tst-001", Owner = "data" })
    error_message = "The module's tags, the Name tag and the entry's own tags should be merged, the entry's winning."
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["resgw-ldo-euw1-tst-001"].timeouts.create == "31m" && aws_vpclattice_resource_gateway.this["resgw-ldo-euw1-tst-001"].timeouts.update == "32m" && aws_vpclattice_resource_gateway.this["resgw-ldo-euw1-tst-001"].timeouts.delete == "33m"
    error_message = "The timeouts of a gateway should pass through."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw1-tst-001"].timeouts.create == "11m" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw1-tst-001"].timeouts.update == "12m" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw1-tst-001"].timeouts.delete == "13m"
    error_message = "The timeouts of a configuration should pass through."
  }
}

run "gateway_settings_pass_through" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0", "sg-0123456789abcdef1"]
        ip_address_type                = "DUALSTACK"
        ipv4_addresses_per_eni         = 4
        resource_config_dns_resolution = "IN_VPC"
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["resgw-ldo-euw2-tst-001"].ip_address_type == "DUALSTACK" && aws_vpclattice_resource_gateway.this["resgw-ldo-euw2-tst-001"].ipv4_addresses_per_eni == 4 && aws_vpclattice_resource_gateway.this["resgw-ldo-euw2-tst-001"].resource_config_dns_resolution == "IN_VPC"
    error_message = "The address type, the number of addresses and the DNS resolution should pass through."
  }

  assert {
    condition     = length(aws_vpclattice_resource_gateway.this["resgw-ldo-euw2-tst-001"].security_group_ids) == 2
    error_message = "Every security group should be attached."
  }
}

run "domain_name" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway       = "resgw-ldo-euw2-tst-001"
        domain_name            = "app.example.com"
        dns_ip_address_type    = "IPV6"
        port_ranges            = ["443", "8000-8010"]
        protocol               = "TCP"
        custom_domain_name     = "app.example.org"
        domain_verification_id = "dv-0123456789abcdef0"
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].type == "SINGLE" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_configuration_definition[0].dns_resource[0].domain_name == "app.example.com" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_configuration_definition[0].dns_resource[0].ip_address_type == "IPV6"
    error_message = "A domain name should be a single configuration with the name and its address type."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].port_ranges == toset(["443", "8000-8010"])
    error_message = "Ports and port ranges should pass through."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].custom_domain_name == "app.example.org" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].domain_verification_id == "dv-0123456789abcdef0"
    error_message = "The custom domain name and its verification should pass through."
  }
}

run "domain_name_is_ipv4_unless_told_otherwise" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        domain_name      = "app.example.com"
        port_ranges      = ["443"]
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_configuration_definition[0].dns_resource[0].ip_address_type == "IPV4"
    error_message = "A domain name should be resolved to IPv4 addresses."
  }
}

run "addresses_in_every_private_range" {
  command = plan

  variables {
    resource_configurations = {
      for name, address in { ten = "10.255.255.254", shared = "100.64.0.1", twelve = "172.31.255.1", sixteen = "192.168.0.1", six = "2001:db8::10" } : "rescfg-${name}" => {
        resource_gateway         = "resgw-ldo-euw2-tst-001"
        ip_address               = address
        port_ranges              = ["443"]
      }
    }
  }

  assert {
    condition     = length(aws_vpclattice_resource_configuration.this) == 5 && aws_vpclattice_resource_configuration.this["rescfg-six"].resource_configuration_definition[0].ip_resource[0].ip_address == "2001:db8::10"
    error_message = "An address in any of the private ranges, and an IPv6 address, should be taken."
  }
}

# AWS manages what is behind the ARN, so there are no ports and no protocol to send.
run "database_by_arn" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        arn              = "arn:aws:rds:eu-west-2:111122223333:db:app"
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].type == "ARN" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_configuration_definition[0].arn_resource[0].arn == "arn:aws:rds:eu-west-2:111122223333:db:app"
    error_message = "An ARN should be a configuration of type ARN."
  }

  assert {
    condition     = local.configurations["rescfg-ldo-euw2-tst-001"].protocol == null && length(aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_configuration_definition[0].dns_resource) == 0
    error_message = "A database should be sent no protocol and no other target."
  }
}

run "cidr_ranges" {
  command = plan

  variables {
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0"]
        resource_config_dns_resolution = "IN_VPC"
      }
    }
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        cidr_ranges      = ["10.20.0.0/24", "2001:db8::/64"]
        port_ranges      = ["53", "443"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        cidr_ranges      = ["0.0.0.0/0"]
        port_ranges      = ["443"]
        protocol         = "TCP"
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].type == "CIDR" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].protocol == "TCP_UDP" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_configuration_definition[0].cidr_resource[0].cidr_ranges == toset(["10.20.0.0/24", "2001:db8::/64"])
    error_message = "Ranges should be a configuration of type CIDR, with UDP for DNS."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-002"].protocol == "TCP"
    error_message = "A protocol that was given should win."
  }

  assert {
    condition     = local.configurations["rescfg-ldo-euw2-tst-001"].allow_association_to_shareable_service_network == null
    error_message = "Ranges cannot be in a service network, so nothing should be sent about it."
  }
}

run "group_and_children" {
  command = apply

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-group" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        type             = "GROUP"
        port_ranges      = ["443"]
      }
      "rescfg-ldo-euw2-tst-name" = {
        resource_configuration_group = "rescfg-ldo-euw2-tst-group"
        domain_name                  = "app.example.com"
        port_ranges                  = ["443"]
      }
      "rescfg-ldo-euw2-tst-address" = {
        resource_configuration_group = "rescfg-ldo-euw2-tst-group"
        type                         = "CHILD"
        ip_address                   = "10.20.0.4"
        port_ranges                  = ["443"]
        timeouts                     = { delete = "15m" }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-group"].type == "GROUP" && length(aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-group"].resource_configuration_definition) == 0
    error_message = "A group should have no target."
  }

  assert {
    condition     = toset(keys(aws_vpclattice_resource_configuration.child)) == toset(["rescfg-ldo-euw2-tst-name", "rescfg-ldo-euw2-tst-address"]) && alltrue([for child in values(aws_vpclattice_resource_configuration.child) : child.type == "CHILD" && child.resource_configuration_group_id == "rcfg-0123456789abcdef0"])
    error_message = "The children should be in the group they name."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.child["rescfg-ldo-euw2-tst-name"].resource_configuration_definition[0].dns_resource[0].domain_name == "app.example.com" && aws_vpclattice_resource_configuration.child["rescfg-ldo-euw2-tst-address"].resource_configuration_definition[0].ip_resource[0].ip_address == "10.20.0.4"
    error_message = "Each child should have its own target."
  }

  assert {
    condition     = local.configurations["rescfg-ldo-euw2-tst-name"].protocol == null && local.configurations["rescfg-ldo-euw2-tst-name"].allow_association_to_shareable_service_network == null
    error_message = "A child should be sent no protocol, which is its group's."
  }

  assert {
    condition     = toset(keys(output.configuration_arns)) == toset(["rescfg-ldo-euw2-tst-group", "rescfg-ldo-euw2-tst-name", "rescfg-ldo-euw2-tst-address"]) && length(output.resource_configurations) == 3
    error_message = "The outputs should have the group and its children together."
  }
}

run "a_gateway_and_a_group_made_elsewhere" {
  command = plan

  variables {
    resource_gateways = {}
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway_identifier = "rgw-0123456789abcdef1"
        ip_address                  = "10.20.0.4"
        port_ranges                 = ["443"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        resource_configuration_group_id = "rcfg-0123456789abcdef1"
        ip_address                      = "10.20.0.5"
        port_ranges                     = ["443"]
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].resource_gateway_identifier == "rgw-0123456789abcdef1"
    error_message = "The id of a gateway made elsewhere should pass through."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-002"].type == "CHILD" && aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-002"].resource_configuration_group_id == "rcfg-0123456789abcdef1"
    error_message = "The id of a group made elsewhere should make the configuration its child."
  }
}

run "resource_policies" {
  command = apply

  variables {
    resource_policies = {
      here = {
        resource_configuration = "rescfg-ldo-euw2-tst-001"
        policy                 = "{\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"AWS\":\"444455556666\"},\"Action\":\"vpc-lattice:GetResourceConfiguration\",\"Resource\":\"*\"}]}"
      }
      elsewhere = {
        resource_arn = "arn:aws:vpc-lattice:eu-west-2:111122223333:resourceconfiguration/rcfg-0123456789abcdef1"
        policy       = "{\"Statement\":[]}"
      }
    }
  }

  assert {
    condition     = endswith(aws_vpclattice_resource_policy.this["here"].resource_arn, "rcfg-0123456789abcdef0") && strcontains(aws_vpclattice_resource_policy.this["here"].policy, "444455556666")
    error_message = "The policy should be on the configuration it names."
  }

  assert {
    condition     = endswith(aws_vpclattice_resource_policy.this["elsewhere"].resource_arn, "rcfg-0123456789abcdef1")
    error_message = "The ARN of a configuration made elsewhere should pass through."
  }
}

# Applied with the mocked provider: none of the references is known when the plan is made.
run "references_known_only_after_apply" {
  command = apply

  module {
    source = "./tests/by_reference"
  }

  assert {
    condition     = output.resource_gateways["resgw-ldo-euw2-tst-001"].vpc_id == "vpc-0123456789abcdef0" && output.resource_gateways["resgw-ldo-euw2-tst-001"].security_group_ids == toset(["sg-0123456789abcdef0"])
    error_message = "A gateway should take a VPC and a security group made in the same run."
  }

  assert {
    condition     = output.resource_configurations["rescfg-ldo-euw2-tst-address"].resource_configuration_definition[0].ip_resource[0].ip_address == "10.0.0.10" && output.resource_configurations["rescfg-ldo-euw2-tst-address"].type == "SINGLE"
    error_message = "A configuration should take an address made in the same run."
  }

  assert {
    condition     = output.resource_configurations["rescfg-ldo-euw2-tst-name"].resource_configuration_definition[0].dns_resource[0].domain_name == "internal-app-0123456789.eu-west-2.elb.amazonaws.com"
    error_message = "A configuration should take a domain name made in the same run."
  }

  assert {
    condition     = output.resource_configurations["rescfg-ldo-euw2-tst-database"].resource_configuration_definition[0].arn_resource[0].arn == "arn:aws:rds:eu-west-2:111122223333:db:app" && output.resource_configurations["rescfg-ldo-euw2-tst-database"].type == "ARN"
    error_message = "A configuration should take a database made in the same run."
  }

  assert {
    condition     = output.resource_configurations["rescfg-ldo-euw2-tst-child"].type == "CHILD" && output.resource_configurations["rescfg-ldo-euw2-tst-child"].resource_configuration_group_id == "rcfg-0123456789abcdef0"
    error_message = "A configuration should take a group made elsewhere in the same run."
  }
}

run "warns_when_there_is_nothing_to_make" {
  command = plan

  variables {
    resource_gateways       = {}
    resource_configurations = {}
  }

  expect_failures = [check.has_resource_gateways_or_configurations]
}

run "warns_when_a_gateway_has_one_subnet" {
  command = plan

  variables {
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [check.gateways_span_two_subnets]
}

# Beside a database, which has no ports at all.
run "warns_when_every_port_is_open" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["1-65535"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        arn              = "arn:aws:rds:eu-west-2:111122223333:db:app"
      }
    }
  }

  expect_failures = [check.configurations_name_their_ports]
}

run "warns_when_a_shareable_service_network_is_allowed" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]

        allow_association_to_shareable_service_network = true
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["rescfg-ldo-euw2-tst-001"].allow_association_to_shareable_service_network == true
    error_message = "The association should be allowed when it is asked for."
  }

  expect_failures = [check.service_network_association_is_closed]
}

# AWS keeps rgw- for its own ids.
run "refuses_a_gateway_name_that_begins_rgw" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "rgw-ldo-euw2-tst-001" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_a_gateway_name_with_capitals" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "Gateway" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_a_gateway_name_of_two_characters" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "gw" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_a_malformed_vpc_id" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id             = "provider-vpc"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_a_gateway_without_a_subnet" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = []
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_a_malformed_subnet_id" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "private-a"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_a_gateway_without_a_security_group" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id     = "vpc-0123456789abcdef0"
        subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_more_than_five_security_groups" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-00000001", "sg-00000002", "sg-00000003", "sg-00000004", "sg-00000005", "sg-00000006"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_a_malformed_security_group_id" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["secgrp-ldo-euw2-tst-001"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_an_unknown_address_type" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        ip_address_type    = "ipv4"
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_too_many_addresses_for_each_interface" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                 = "vpc-0123456789abcdef0"
        subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids     = ["sg-0123456789abcdef0"]
        ipv4_addresses_per_eni = 63
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_ipv4_addresses_on_an_ipv6_gateway" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                 = "vpc-0123456789abcdef0"
        subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids     = ["sg-0123456789abcdef0"]
        ip_address_type        = "IPV6"
        ipv4_addresses_per_eni = 16
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_an_unknown_dns_resolution" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0"]
        resource_config_dns_resolution = "PRIVATE"
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "refuses_dns_in_the_vpc_on_an_ipv6_gateway" {
  command = plan

  variables {
    resource_configurations = {}
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0"]
        ip_address_type                = "IPV6"
        resource_config_dns_resolution = "IN_VPC"
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

# AWS keeps rcfg- for its own ids.
run "refuses_a_configuration_name_that_begins_rcfg" {
  command = plan

  variables {
    resource_configurations = {
      "rcfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_configuration_name_with_two_hyphens_together" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg--ldo" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_configuration_without_a_target" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_two_targets" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
        domain_name      = "app.example.com"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_target_on_a_group" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
        type             = "GROUP"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_an_unknown_type" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
        type             = "Single"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_type_that_does_not_fit_the_target" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
        type             = "CIDR"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_configuration_without_a_gateway" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        ip_address  = "10.20.0.4"
        port_ranges = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_two_gateways" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway            = "resgw-ldo-euw2-tst-001"
        ip_address                  = "10.20.0.4"
        port_ranges                 = ["443"]
        resource_gateway_identifier = "rgw-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_gateway_that_is_not_in_this_call" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-002"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

# AWS answers with the id, so an ARN would replace the configuration at every plan.
run "refuses_an_arn_as_the_gateway_identifier" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        ip_address                  = "10.20.0.4"
        port_ranges                 = ["443"]
        resource_gateway_identifier = "arn:aws:vpc-lattice:eu-west-2:111122223333:resourcegateway/rgw-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_group_that_is_not_in_this_call" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        ip_address                   = "10.20.0.4"
        port_ranges                  = ["443"]
        resource_configuration_group = "rescfg-ldo-euw2-tst-002"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_child_of_a_configuration_that_is_not_a_group" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        ip_address                   = "10.20.0.4"
        port_ranges                  = ["443"]
        resource_configuration_group = "rescfg-ldo-euw2-tst-001"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_group_given_twice" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        type             = "GROUP"
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        ip_address                      = "10.20.0.4"
        port_ranges                     = ["443"]
        resource_configuration_group    = "rescfg-ldo-euw2-tst-001"
        resource_configuration_group_id = "rcfg-0123456789abcdef0"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_malformed_group_id" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        ip_address                      = "10.20.0.4"
        port_ranges                     = ["443"]
        resource_configuration_group_id = "rescfg-ldo-euw2-tst-002"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_gateway_on_a_child" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        type             = "GROUP"
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        resource_gateway             = "resgw-ldo-euw2-tst-001"
        ip_address                   = "10.20.0.4"
        port_ranges                  = ["443"]
        resource_configuration_group = "rescfg-ldo-euw2-tst-001"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_protocol_on_a_child" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        type             = "GROUP"
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        ip_address                   = "10.20.0.4"
        port_ranges                  = ["443"]
        resource_configuration_group = "rescfg-ldo-euw2-tst-001"
        protocol                     = "TCP"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_database_in_a_group" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        type             = "GROUP"
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        resource_configuration_group = "rescfg-ldo-euw2-tst-001"
        arn                          = "arn:aws:rds:eu-west-2:111122223333:db:app"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_public_address" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "203.0.113.10"
        port_ranges      = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_an_address_just_outside_a_private_range" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "172.32.0.1"
        port_ranges      = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_range_as_the_address" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.0/24"
        port_ranges      = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_an_address_with_leading_zeros" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.020.0.4"
        port_ranges      = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_name_as_the_address" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "app.example.com"
        port_ranges      = ["443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_an_unknown_address_type_for_a_domain_name" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway    = "resgw-ldo-euw2-tst-001"
        port_ranges         = ["443"]
        domain_name         = "app.example.com"
        dns_ip_address_type = "DUALSTACK"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_range_that_does_not_begin_at_its_first_address" {
  command = plan

  variables {
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0"]
        resource_config_dns_resolution = "IN_VPC"
      }
    }

    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
        cidr_ranges      = ["10.20.0.4/24"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_the_whole_network_beside_another_range" {
  command = plan

  variables {
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0"]
        resource_config_dns_resolution = "IN_VPC"
      }
    }

    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
        cidr_ranges      = ["0.0.0.0/0", "10.20.0.0/24"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_more_than_ten_ranges" {
  command = plan

  variables {
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0"]
        resource_config_dns_resolution = "IN_VPC"
      }
    }

    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
        cidr_ranges      = [for number in range(11) : "10.20.${number}.0/24"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_custom_domain_name_for_ranges" {
  command = plan

  variables {
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0"]
        resource_config_dns_resolution = "IN_VPC"
      }
    }

    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway   = "resgw-ldo-euw2-tst-001"
        port_ranges        = ["443"]
        cidr_ranges        = ["10.20.0.0/24"]
        custom_domain_name = "app.example.com"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_ranges_on_a_gateway_with_public_dns" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
        cidr_ranges      = ["10.20.0.0/24"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_database_on_a_gateway_with_dns_in_the_vpc" {
  command = plan

  variables {
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0"]
        resource_config_dns_resolution = "IN_VPC"
      }
    }

    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        arn              = "arn:aws:rds:eu-west-2:111122223333:db:app"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_configuration_without_ports" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_group_without_ports" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        type             = "GROUP"
        resource_gateway = "resgw-ldo-euw2-tst-001"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_ports_on_a_database" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        arn              = "arn:aws:rds:eu-west-2:111122223333:db:app"
        port_ranges      = ["5432"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_port_zero" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["0-443"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_port_above_65535" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443", "65536"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_port_range_the_wrong_way_round" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["8010-8000"]
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_an_unknown_protocol" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
        protocol         = "UDP"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_udp_on_an_address" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        ip_address       = "10.20.0.4"
        port_ranges      = ["443"]
        protocol         = "TCP_UDP"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_protocol_on_a_database" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway = "resgw-ldo-euw2-tst-001"
        arn              = "arn:aws:rds:eu-west-2:111122223333:db:app"
        protocol         = "TCP"
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_service_network_for_ranges" {
  command = plan

  variables {
    resource_gateways = {
      "resgw-ldo-euw2-tst-001" = {
        vpc_id                         = "vpc-0123456789abcdef0"
        subnet_ids                     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids             = ["sg-0123456789abcdef0"]
        resource_config_dns_resolution = "IN_VPC"
      }
    }

    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_gateway                               = "resgw-ldo-euw2-tst-001"
        port_ranges                                    = ["443"]
        cidr_ranges                                    = ["10.20.0.0/24"]
        allow_association_to_shareable_service_network = true
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_service_network_for_a_child" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        type             = "GROUP"
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        ip_address                                     = "10.20.0.4"
        port_ranges                                    = ["443"]
        resource_configuration_group                   = "rescfg-ldo-euw2-tst-001"
        allow_association_to_shareable_service_network = true
      }
    }
  }

  expect_failures = [var.resource_configurations]
}

run "refuses_a_policy_without_a_configuration" {
  command = plan

  variables {
    resource_policies = {
      consumer = {
        policy = "{\"Statement\":[]}"
      }
    }
  }

  expect_failures = [var.resource_policies]
}

run "refuses_a_policy_with_two_configurations" {
  command = plan

  variables {
    resource_policies = {
      consumer = {
        resource_configuration = "rescfg-ldo-euw2-tst-001"
        resource_arn           = "arn:aws:vpc-lattice:eu-west-2:111122223333:resourceconfiguration/rcfg-0123456789abcdef1"
        policy                 = "{\"Statement\":[]}"
      }
    }
  }

  expect_failures = [var.resource_policies]
}

run "refuses_a_policy_on_a_configuration_that_is_not_in_this_call" {
  command = plan

  variables {
    resource_policies = {
      consumer = {
        resource_configuration = "rescfg-ldo-euw2-tst-002"
        policy                 = "{\"Statement\":[]}"
      }
    }
  }

  expect_failures = [var.resource_policies]
}

run "refuses_a_policy_on_a_child" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        type             = "GROUP"
        resource_gateway = "resgw-ldo-euw2-tst-001"
        port_ranges      = ["443"]
      }
      "rescfg-ldo-euw2-tst-002" = {
        resource_configuration_group = "rescfg-ldo-euw2-tst-001"
        ip_address                   = "10.20.0.4"
        port_ranges                  = ["443"]
      }
    }

    resource_policies = {
      consumer = {
        resource_configuration = "rescfg-ldo-euw2-tst-002"
        policy                 = "{\"Statement\":[]}"
      }
    }
  }

  expect_failures = [var.resource_policies]
}

run "refuses_a_policy_on_a_child_of_a_group_made_elsewhere" {
  command = plan

  variables {
    resource_configurations = {
      "rescfg-ldo-euw2-tst-001" = {
        resource_configuration_group_id = "rcfg-0123456789abcdef1"
        ip_address                      = "10.20.0.4"
        port_ranges                     = ["443"]
      }
    }

    resource_policies = {
      consumer = {
        resource_configuration = "rescfg-ldo-euw2-tst-001"
        policy                 = "{\"Statement\":[]}"
      }
    }
  }

  expect_failures = [var.resource_policies]
}

run "refuses_a_policy_that_is_not_json" {
  command = plan

  variables {
    resource_policies = {
      consumer = {
        resource_configuration = "rescfg-ldo-euw2-tst-001"
        policy                 = "everything"
      }
    }
  }

  expect_failures = [var.resource_policies]
}
