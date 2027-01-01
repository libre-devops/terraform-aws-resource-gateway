# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# The module does nothing without at least one of either. Each is of use without the other.
check "has_resource_gateways_or_configurations" {
  assert {
    condition     = length(var.resource_gateways) + length(var.resource_configurations) > 0
    error_message = "No resource_gateways and no resource_configurations were supplied, so this module creates nothing."
  }
}

# The ports are the one limit on what a consumer reaches at the address.
check "configurations_name_their_ports" {
  assert {
    condition     = alltrue([for configuration in values(var.resource_configurations) : !contains(configuration.port_ranges, "1-65535")])
    error_message = "A configuration has the port range 1-65535, so a consumer reaches every port of the resource. Name the ports it answers on."
  }
}

check "gateways_span_two_subnets" {
  assert {
    condition     = alltrue([for gateway in values(var.resource_gateways) : length(gateway.subnet_ids) != 1])
    error_message = "A resource gateway has one subnet only, so it goes when its Availability Zone does, and a consumer's endpoint has to be in that zone too. Add a subnet in a second zone now: a later change makes a new gateway."
  }
}

# An account the configuration is shared with could then pass it on.
check "service_network_association_is_closed" {
  assert {
    condition     = alltrue([for configuration in values(var.resource_configurations) : !configuration.allow_association_to_shareable_service_network])
    error_message = "A configuration has allow_association_to_shareable_service_network = true, so an account it is shared with can put it in a service network and share that with other accounts."
  }
}
