# Resource gateways and resource configurations keyed by name: one private address, domain name or
# database, published to other VPCs and accounts through AWS PrivateLink with no load balancer in front.

locals {
  # Only a group has to say its type. The others follow from what they were given.
  typed_configurations = {
    for name, configuration in var.resource_configurations : name => merge(configuration, {
      type = (
        configuration.type != null ? configuration.type :
        length(configuration.cidr_ranges) > 0 ? "CIDR" :
        configuration.arn != null ? "ARN" :
        configuration.resource_configuration_group != null || configuration.resource_configuration_group_id != null ? "CHILD" :
        "SINGLE"
      )
    })
  }

  # The provider refuses a protocol on a child or a database, and asks for one on every other type. Only
  # a single configuration, a group and a database can go in a service network.
  configurations = {
    for name, configuration in local.typed_configurations : name => merge(configuration, {
      protocol = configuration.protocol != null ? configuration.protocol : lookup({ CIDR = "TCP_UDP", GROUP = "TCP", SINGLE = "TCP" }, configuration.type, null)

      allow_association_to_shareable_service_network = (
        contains(["ARN", "GROUP", "SINGLE"], configuration.type) ? configuration.allow_association_to_shareable_service_network : null
      )
    })
  }

  built_configurations = merge(aws_vpclattice_resource_configuration.this, aws_vpclattice_resource_configuration.child)
}

resource "aws_vpclattice_resource_gateway" "this" {
  for_each = var.resource_gateways

  name   = each.key
  region = var.region
  tags   = merge(var.tags, { Name = each.key }, each.value.tags)

  vpc_id             = each.value.vpc_id
  subnet_ids         = each.value.subnet_ids
  security_group_ids = each.value.security_group_ids

  ip_address_type                = each.value.ip_address_type
  ipv4_addresses_per_eni         = each.value.ipv4_addresses_per_eni
  resource_config_dns_resolution = each.value.resource_config_dns_resolution

  timeouts {
    create = each.value.timeouts.create
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }
}

resource "aws_vpclattice_resource_configuration" "this" {
  for_each = { for name, configuration in local.configurations : name => configuration if configuration.resource_configuration_group == null }

  name   = each.key
  region = var.region
  tags   = merge(var.tags, { Name = each.key }, each.value.tags)

  type                            = each.value.type
  resource_gateway_identifier     = each.value.resource_gateway != null ? aws_vpclattice_resource_gateway.this[each.value.resource_gateway].id : each.value.resource_gateway_identifier
  resource_configuration_group_id = each.value.resource_configuration_group_id

  port_ranges                                    = length(each.value.port_ranges) > 0 ? each.value.port_ranges : null
  protocol                                       = each.value.protocol
  allow_association_to_shareable_service_network = each.value.allow_association_to_shareable_service_network

  custom_domain_name     = each.value.custom_domain_name
  domain_verification_id = each.value.domain_verification_id

  # A group has no target of its own. It always says its type, so the input is known at plan.
  dynamic "resource_configuration_definition" {
    for_each = var.resource_configurations[each.key].type == "GROUP" ? [] : [each.value]

    content {
      dynamic "arn_resource" {
        for_each = resource_configuration_definition.value.arn != null ? [resource_configuration_definition.value.arn] : []

        content {
          arn = arn_resource.value
        }
      }

      dynamic "cidr_resource" {
        for_each = length(resource_configuration_definition.value.cidr_ranges) > 0 ? [resource_configuration_definition.value.cidr_ranges] : []

        content {
          cidr_ranges = cidr_resource.value
        }
      }

      dynamic "dns_resource" {
        for_each = resource_configuration_definition.value.domain_name != null ? [resource_configuration_definition.value] : []

        content {
          domain_name     = dns_resource.value.domain_name
          ip_address_type = dns_resource.value.dns_ip_address_type
        }
      }

      dynamic "ip_resource" {
        for_each = resource_configuration_definition.value.ip_address != null ? [resource_configuration_definition.value.ip_address] : []

        content {
          ip_address = ip_resource.value
        }
      }
    }
  }

  timeouts {
    create = each.value.timeouts.create
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }
}

# A resource cannot refer to itself, so the children of a group in this call are a resource block of their
# own. The rest of the block is the one above.
resource "aws_vpclattice_resource_configuration" "child" {
  for_each = { for name, configuration in local.configurations : name => configuration if configuration.resource_configuration_group != null }

  name   = each.key
  region = var.region
  tags   = merge(var.tags, { Name = each.key }, each.value.tags)

  type                            = each.value.type
  resource_gateway_identifier     = each.value.resource_gateway_identifier
  resource_configuration_group_id = aws_vpclattice_resource_configuration.this[each.value.resource_configuration_group].id

  port_ranges                                    = each.value.port_ranges
  protocol                                       = each.value.protocol
  allow_association_to_shareable_service_network = each.value.allow_association_to_shareable_service_network

  custom_domain_name     = each.value.custom_domain_name
  domain_verification_id = each.value.domain_verification_id

  resource_configuration_definition {
    dynamic "arn_resource" {
      for_each = each.value.arn != null ? [each.value.arn] : []

      content {
        arn = arn_resource.value
      }
    }

    dynamic "cidr_resource" {
      for_each = length(each.value.cidr_ranges) > 0 ? [each.value.cidr_ranges] : []

      content {
        cidr_ranges = cidr_resource.value
      }
    }

    dynamic "dns_resource" {
      for_each = each.value.domain_name != null ? [each.value] : []

      content {
        domain_name     = dns_resource.value.domain_name
        ip_address_type = dns_resource.value.dns_ip_address_type
      }
    }

    dynamic "ip_resource" {
      for_each = each.value.ip_address != null ? [each.value.ip_address] : []

      content {
        ip_address = ip_resource.value
      }
    }
  }

  timeouts {
    create = each.value.timeouts.create
    update = each.value.timeouts.update
    delete = each.value.timeouts.delete
  }
}

# For a policy of your own. A share in AWS RAM writes its policy by itself.
resource "aws_vpclattice_resource_policy" "this" {
  for_each = var.resource_policies

  region = var.region

  resource_arn = each.value.resource_configuration != null ? local.built_configurations[each.value.resource_configuration].arn : each.value.resource_arn
  policy       = each.value.policy
}
