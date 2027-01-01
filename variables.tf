variable "region" {
  description = "Region to create the gateways and configurations in. Unset means the provider's region. It has to be the Region of the gateways' VPC."
  type        = string
  default     = null
}

variable "resource_configurations" {
  description = <<-EOT
    Resource configurations to create, keyed by name: 3 to 40 lowercase letters, digits and single
    hyphens, not beginning rcfg-. The name is unique in the account.

    TARGET: each configuration has exactly one of these, and a group has none:
    - ip_address, one address. An IPv4 address is in 10.0.0.0/8, 100.64.0.0/10, 172.16.0.0/12 or
      192.168.0.0/16. An IPv6 address is one of the gateway's VPC.
    - domain_name, a name the gateway can resolve. dns_ip_address_type is IPV4 or IPV6.
    - arn, an Amazon RDS database that is not publicly accessible.
    - cidr_ranges, 1 to 10 ranges that a consumer reaches through an endpoint of type Tunnel.
      0.0.0.0/0 or ::/0, which is the whole network, goes alone.

    GATEWAY: resource_gateway is a key of resource_gateways, and resource_gateway_identifier the id of a
    gateway made elsewhere. Give one of them. A child takes neither: it uses its group's. A
    configuration with cidr_ranges needs a gateway with resource_config_dns_resolution = "IN_VPC", and
    one with arn a gateway without it.

    PORTS: port_ranges is required, such as ["443"] or ["5432", "8000-8010"]. Nothing else gets through. A
    configuration with arn takes none, because AWS manages what is behind it. protocol is TCP, and TCP_UDP
    for cidr_ranges, where UDP is for DNS only and needs port 53 in port_ranges.

    GROUPS: type = "GROUP" makes a group, which is shared as one. A child of it is a configuration with an
    ip_address or a domain_name, and with resource_configuration_group, a key of this same call, or
    resource_configuration_group_id, the id of a group made elsewhere. type is worked out for every
    configuration that is not a group: SINGLE, CHILD, ARN or CIDR.

    SECURE DEFAULT: allow_association_to_shareable_service_network = false, so an account this is shared
    with cannot put it in a service network that is shared with others. True allows that, for a single
    configuration, a group or a database.

    custom_domain_name is a name of your own for the resource, and domain_verification_id the id of the
    domain verification that proves it is yours. Consumers see the name, and get it in their own DNS when
    their endpoint has private DNS on. Not for cidr_ranges.

    ip_address, cidr_ranges, port_ranges and allow_association_to_shareable_service_network change in
    place. A change of anything else but the tags makes a new configuration with a new ARN, which needs new
    endpoints. tags are added to the module's tags. timeouts sets the timeouts of a configuration; each
    key left unset uses the provider's default.
  EOT
  type = map(object({
    resource_gateway            = optional(string)
    resource_gateway_identifier = optional(string)

    ip_address          = optional(string)
    domain_name         = optional(string)
    dns_ip_address_type = optional(string, "IPV4")
    arn                 = optional(string)
    cidr_ranges         = optional(list(string), [])

    port_ranges = optional(list(string), [])
    protocol    = optional(string)

    type                            = optional(string)
    resource_configuration_group    = optional(string)
    resource_configuration_group_id = optional(string)

    allow_association_to_shareable_service_network = optional(bool, false)

    custom_domain_name     = optional(string)
    domain_verification_id = optional(string)

    tags = optional(map(string), {})

    timeouts = optional(object({
      create = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.resource_configurations) : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", name)) && length(name) >= 3 && length(name) <= 40 && !startswith(name, "rcfg-")])
    error_message = "A configuration's name must be 3 to 40 lowercase letters, digits and single hyphens, with no hyphen at either end, and must not begin with rcfg-."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) : configuration.type == null ? true : contains(["ARN", "CHILD", "CIDR", "GROUP", "SINGLE"], configuration.type) && (
        configuration.type == "GROUP" ? true : configuration.type == (
          length(configuration.cidr_ranges) > 0 ? "CIDR" :
          configuration.arn != null ? "ARN" :
          configuration.resource_configuration_group != null || configuration.resource_configuration_group_id != null ? "CHILD" :
          "SINGLE"
        )
      )
    ])
    error_message = "type is GROUP for a group, and can be left out of every other configuration. When it is given it must fit the target: CIDR for cidr_ranges, ARN for arn, CHILD for a member of a group, and SINGLE for any other ip_address or domain_name."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) : length([
        for given in [
          configuration.ip_address != null, configuration.domain_name != null, configuration.arn != null, length(configuration.cidr_ranges) > 0
        ] : given if given
      ]) == (configuration.type == "GROUP" ? 0 : 1)
    ])
    error_message = "Each configuration needs exactly one of ip_address, domain_name, arn and cidr_ranges. A group, which has type = \"GROUP\", has none of them: its children do."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) : length([
        for given in [configuration.resource_gateway != null, configuration.resource_gateway_identifier != null] : given if given
      ]) == (configuration.resource_configuration_group != null || configuration.resource_configuration_group_id != null ? 0 : 1)
    ])
    error_message = "Each configuration needs exactly one of resource_gateway and resource_gateway_identifier. A child of a group has neither: it uses the gateway of its group."
  }

  validation {
    condition     = alltrue([for configuration in values(var.resource_configurations) : configuration.resource_gateway == null ? true : contains(keys(var.resource_gateways), configuration.resource_gateway)])
    error_message = "resource_gateway must be the key of one of resource_gateways. For a gateway made elsewhere, give its id in resource_gateway_identifier."
  }

  validation {
    condition     = alltrue([for configuration in values(var.resource_configurations) : configuration.resource_gateway_identifier == null ? true : can(regex("^rgw-[0-9a-z]+$", configuration.resource_gateway_identifier))])
    error_message = "resource_gateway_identifier must be the id of a resource gateway, such as rgw-0123456789abcdef0."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) :
      configuration.resource_configuration_group == null ? true : configuration.resource_configuration_group_id == null && try(var.resource_configurations[configuration.resource_configuration_group].type == "GROUP", false)
    ])
    error_message = "resource_configuration_group must be the key of one of resource_configurations that has type = \"GROUP\". For a group made elsewhere, give its id in resource_configuration_group_id, and not both."
  }

  validation {
    condition     = alltrue([for configuration in values(var.resource_configurations) : configuration.resource_configuration_group_id == null ? true : can(regex("^rcfg-[0-9a-z]+$", configuration.resource_configuration_group_id))])
    error_message = "resource_configuration_group_id must be the id of a resource configuration, such as rcfg-0123456789abcdef0."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) : configuration.resource_configuration_group == null && configuration.resource_configuration_group_id == null ? true : (
        configuration.type != "GROUP" && configuration.arn == null && length(configuration.cidr_ranges) == 0 && configuration.protocol == null
      )
    ])
    error_message = "A child of a group has an ip_address or a domain_name, and takes no protocol: it has its group's."
  }

  # The last line refuses an address that is written with leading zeros.
  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) : configuration.ip_address == null ? true : try(
        strcontains(configuration.ip_address, ":") ? cidrhost("${configuration.ip_address}/128", 0) != "" : (
          contains([
            cidrhost("${configuration.ip_address}/8", 0) == "10.0.0.0",
            cidrhost("${configuration.ip_address}/10", 0) == "100.64.0.0",
            cidrhost("${configuration.ip_address}/12", 0) == "172.16.0.0",
            cidrhost("${configuration.ip_address}/16", 0) == "192.168.0.0",
          ], true) &&
          cidrhost("${configuration.ip_address}/32", 0) == configuration.ip_address
        ),
        false
      )
    ])
    error_message = "ip_address must be one private address: an IPv4 address in 10.0.0.0/8, 100.64.0.0/10, 172.16.0.0/12 or 192.168.0.0/16, such as 10.20.0.4, or an IPv6 address of the gateway's VPC. AWS takes no public address."
  }

  validation {
    condition     = alltrue([for configuration in values(var.resource_configurations) : contains(["IPV4", "IPV6"], configuration.dns_ip_address_type)])
    error_message = "dns_ip_address_type must be IPV4 or IPV6."
  }

  # The first address of the range has to be the address that was written.
  validation {
    condition = alltrue(flatten([
      for configuration in values(var.resource_configurations) : [
        for range in configuration.cidr_ranges : try(
          strcontains(range, ":") ? cidrhost(range, 0) == cidrhost("${split("/", range)[0]}/128", 0) : cidrhost(range, 0) == split("/", range)[0],
          false
        ) && (!endswith(range, "/0") || length(configuration.cidr_ranges) == 1)
      ]
    ]))
    error_message = "cidr_ranges must be ranges written from their first address, such as 10.20.0.0/24. 0.0.0.0/0 and ::/0 go alone."
  }

  validation {
    condition     = alltrue([for configuration in values(var.resource_configurations) : length(configuration.cidr_ranges) <= 10])
    error_message = "A configuration takes up to 10 cidr_ranges."
  }

  validation {
    condition     = alltrue([for configuration in values(var.resource_configurations) : configuration.custom_domain_name == null || length(configuration.cidr_ranges) == 0])
    error_message = "A configuration with cidr_ranges takes no custom_domain_name."
  }

  validation {
    condition     = alltrue([for configuration in values(var.resource_configurations) : configuration.arn != null ? length(configuration.port_ranges) == 0 : length(configuration.port_ranges) > 0])
    error_message = "Each configuration needs port_ranges, such as [\"443\"]: which ports a resource answers on is for you to say. A configuration with arn takes none, because AWS manages what is behind it."
  }

  validation {
    condition = alltrue(flatten([
      for configuration in values(var.resource_configurations) : [
        for range in configuration.port_ranges : try(
          can(regex("^[1-9][0-9]{0,4}(-[1-9][0-9]{0,4})?$", range)) &&
          tonumber(reverse(split("-", range))[0]) <= 65535 &&
          tonumber(split("-", range)[0]) <= tonumber(reverse(split("-", range))[0]),
          false
        )
      ]
    ]))
    error_message = "port_ranges must be ports, such as 443, or ranges with the lower port first, such as 8000-8010. Ports are 1 to 65535."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) : configuration.protocol == null ? true : configuration.arn == null && (
        configuration.protocol == "TCP" || (configuration.protocol == "TCP_UDP" && length(configuration.cidr_ranges) > 0)
      )
    ])
    error_message = "protocol must be TCP, or TCP_UDP for a configuration with cidr_ranges. A configuration with arn takes none."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) : configuration.resource_gateway == null || length(configuration.cidr_ranges) == 0 ? true : try(
        var.resource_gateways[configuration.resource_gateway].resource_config_dns_resolution, "IN_VPC"
      ) == "IN_VPC"
    ])
    error_message = "A configuration with cidr_ranges needs a gateway with resource_config_dns_resolution = \"IN_VPC\"."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) : configuration.resource_gateway == null || configuration.arn == null ? true : try(
        var.resource_gateways[configuration.resource_gateway].resource_config_dns_resolution, null
      ) != "IN_VPC"
    ])
    error_message = "A configuration with arn cannot use a gateway with resource_config_dns_resolution = \"IN_VPC\". Give it a gateway of its own."
  }

  validation {
    condition = alltrue([
      for configuration in values(var.resource_configurations) : !configuration.allow_association_to_shareable_service_network || (
        configuration.resource_configuration_group == null && configuration.resource_configuration_group_id == null && length(configuration.cidr_ranges) == 0
      )
    ])
    error_message = "allow_association_to_shareable_service_network is for a single configuration, a group or a database. A child goes where its group does, and a configuration with cidr_ranges cannot be in a service network."
  }
}

variable "resource_gateways" {
  description = <<-EOT
    Resource gateways to create, keyed by name: 3 to 40 lowercase letters, digits and single hyphens, not
    beginning rgw-. The name is unique in the account. A gateway is the way in to its VPC for what the
    configurations name, and has a network interface in each of its subnets.

    REQUIRED: vpc_id, subnet_ids and security_group_ids, all by reference.
    - subnet_ids has a subnet in two or more Availability Zones. A consumer's endpoint needs at least one
      zone in common with the gateway.
    - security_group_ids is 1 to 5 groups of that VPC. Their egress rules decide what the gateway
      reaches, so each target needs a rule that lets its ports out to it.

    LEFT TO AWS unless given:
    - ip_address_type: IPV4, IPV6 or DUALSTACK. It has to fit the subnets and the resources.
    - ipv4_addresses_per_eni: 1 to 62, and 16 from AWS. Connections to the resources come from these
      addresses, so more of them carry more connections at once. Not for IPV6.
    - resource_config_dns_resolution: PUBLIC, which is AWS's own, or IN_VPC, which asks the DNS servers of
      the VPC. A domain_name that is in a private hosted zone or on a DNS server of your own needs IN_VPC.

    Only security_group_ids and tags change in place. A change of anything else, the subnets included,
    makes a new gateway, and new configurations on it. tags are added to the module's tags. timeouts sets
    the timeouts of a gateway; each key left unset uses the provider's default.
  EOT
  type = map(object({
    vpc_id             = string
    subnet_ids         = list(string)
    security_group_ids = optional(list(string), [])

    ip_address_type                = optional(string)
    ipv4_addresses_per_eni         = optional(number)
    resource_config_dns_resolution = optional(string)

    tags = optional(map(string), {})

    timeouts = optional(object({
      create = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.resource_gateways) : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", name)) && length(name) >= 3 && length(name) <= 40 && !startswith(name, "rgw-")])
    error_message = "A gateway's name must be 3 to 40 lowercase letters, digits and single hyphens, with no hyphen at either end, and must not begin with rgw-."
  }

  validation {
    condition     = alltrue([for gateway in values(var.resource_gateways) : can(regex("^vpc-[0-9a-f]+$", gateway.vpc_id))])
    error_message = "vpc_id must be the id of a VPC, such as vpc-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for gateway in values(var.resource_gateways) : length(gateway.subnet_ids) > 0])
    error_message = "A gateway needs at least one subnet in subnet_ids, and should have two in different Availability Zones."
  }

  validation {
    condition     = alltrue(flatten([for gateway in values(var.resource_gateways) : [for id in gateway.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]]))
    error_message = "subnet_ids must be ids of subnets, such as subnet-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for gateway in values(var.resource_gateways) : length(gateway.security_group_ids) > 0 && length(gateway.security_group_ids) <= 5])
    error_message = "A gateway needs 1 to 5 security groups in security_group_ids. Their egress rules decide what the gateway reaches."
  }

  validation {
    condition     = alltrue(flatten([for gateway in values(var.resource_gateways) : [for id in gateway.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]]))
    error_message = "security_group_ids must be ids of security groups, such as sg-0123456789abcdef0."
  }

  validation {
    condition     = alltrue([for gateway in values(var.resource_gateways) : gateway.ip_address_type == null ? true : contains(["DUALSTACK", "IPV4", "IPV6"], gateway.ip_address_type)])
    error_message = "ip_address_type must be IPV4, IPV6 or DUALSTACK."
  }

  validation {
    condition = alltrue([
      for gateway in values(var.resource_gateways) : gateway.ipv4_addresses_per_eni == null ? true : (
        gateway.ipv4_addresses_per_eni >= 1 && gateway.ipv4_addresses_per_eni <= 62 && floor(gateway.ipv4_addresses_per_eni) == gateway.ipv4_addresses_per_eni && gateway.ip_address_type != "IPV6"
      )
    ])
    error_message = "ipv4_addresses_per_eni must be a whole number from 1 to 62, and a gateway with ip_address_type = \"IPV6\" takes none."
  }

  validation {
    condition = alltrue([
      for gateway in values(var.resource_gateways) : gateway.resource_config_dns_resolution == null ? true : (
        gateway.resource_config_dns_resolution == "PUBLIC" || (gateway.resource_config_dns_resolution == "IN_VPC" && gateway.ip_address_type != "IPV6")
      )
    ])
    error_message = "resource_config_dns_resolution must be PUBLIC or IN_VPC. A gateway with ip_address_type = \"IPV6\" cannot have IN_VPC."
  }
}

variable "resource_policies" {
  description = <<-EOT
    Resource policies to attach, keyed by a label of your own. A resource policy says which accounts may use
    a resource configuration, and holds the same actions and conditions as the AWS RAM permission for it.
    A share in AWS RAM writes that policy by itself, so this stays empty unless you share without AWS RAM.

    Each one has policy, a JSON document, and exactly one of resource_configuration, a key of
    resource_configurations, and resource_arn, the ARN of a configuration made elsewhere. A child takes no
    policy: it is shared with its group.
  EOT
  type = map(object({
    resource_configuration = optional(string)
    resource_arn           = optional(string)
    policy                 = string
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for policy in values(var.resource_policies) : length([for given in [policy.resource_configuration != null, policy.resource_arn != null] : given if given]) == 1
    ])
    error_message = "Each policy needs exactly one of resource_configuration and resource_arn."
  }

  validation {
    condition = alltrue([
      for policy in values(var.resource_policies) : policy.resource_configuration == null ? true : try(
        var.resource_configurations[policy.resource_configuration].resource_configuration_group == null && var.resource_configurations[policy.resource_configuration].resource_configuration_group_id == null, false
      )
    ])
    error_message = "A policy's resource_configuration must be the key of one of resource_configurations that is not a child: a child is shared with its group. For a configuration made elsewhere, give its ARN in resource_arn."
  }

  validation {
    condition     = alltrue([for policy in values(var.resource_policies) : can(jsondecode(policy.policy))])
    error_message = "policy must be a JSON document, such as the json of an aws_iam_policy_document."
  }
}

variable "tags" {
  description = "Tags to apply to the gateways and the configurations. Each one also gets a Name tag, which is its own name."
  type        = map(string)
  default     = {}
  nullable    = false
}
