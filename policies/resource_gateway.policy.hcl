# What this module asks of a resource gateway and a resource configuration. In an HCP Terraform or Terraform Enterprise
# policy set they check every aws_vpclattice_resource_gateway and aws_vpclattice_resource_configuration in a plan,
# whichever module or resource block it comes from.
policy {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

resource_policy "aws_vpclattice_resource_gateway" "resource_gateway_has_security_groups" {
  enforcement_level = "advisory"

  enforce {
    # The groups of a new gateway that names none are not known until AWS has answered. So this finds a gateway whose
    # groups are set to an empty list, and not one that leaves them out.
    condition     = attrs.security_group_ids != null ? core::length(attrs.security_group_ids) > 0 : false
    error_message = "Set security_group_ids to a group whose egress rules name the resources behind the gateway and their ports."
  }
}

resource_policy "aws_vpclattice_resource_gateway" "resource_gateway_has_a_name_tag" {
  enforcement_level = "advisory"

  enforce {
    condition     = core::try(attrs.tags["Name"] != null && attrs.tags["Name"] != "", false)
    error_message = "Set a Name tag, so that the gateway can be found by its name among the other resources of the VPC."
  }
}

resource_policy "aws_vpclattice_resource_configuration" "resource_configuration_names_its_ports" {
  enforcement_level = "advisory"

  # AWS manages what is behind an ARN, so a configuration of that type has no ports of its own.
  filter = attrs.type != "ARN"

  enforce {
    condition     = attrs.port_ranges != null ? core::length(attrs.port_ranges) > 0 && core::alltrue([for range in attrs.port_ranges : range != "1-65535"]) : false
    error_message = "Set port_ranges to the ports the resource answers on, so that consumers reach those and no others."
  }
}
