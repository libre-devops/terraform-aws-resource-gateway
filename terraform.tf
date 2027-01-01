terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # A resource configuration for a list of CIDR ranges arrived in 6.71.0.
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.71.0, < 7.0.0"
    }
  }
}
