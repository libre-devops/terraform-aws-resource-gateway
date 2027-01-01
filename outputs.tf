output "configuration_arns" {
  description = "Map of resource configuration name to ARN: what a VPC endpoint takes as resource_configuration_arn, and what AWS RAM shares with another account."
  value       = { for name, configuration in local.built_configurations : name => configuration.arn }
}

output "configuration_ids" {
  description = "Map of resource configuration name to id: what a child made elsewhere takes as its group."
  value       = { for name, configuration in local.built_configurations : name => configuration.id }
}

output "domain_verification_arns" {
  description = "Map of resource configuration name to the ARN of the domain verification of its custom domain name. Null for a configuration without one."
  value       = { for name, configuration in local.built_configurations : name => configuration.domain_verification_arn }
}

output "gateway_arns" {
  description = "Map of resource gateway name to ARN."
  value       = { for name, gateway in aws_vpclattice_resource_gateway.this : name => gateway.arn }
}

output "gateway_ids" {
  description = "Map of resource gateway name to id: what a configuration made elsewhere takes as resource_gateway_identifier."
  value       = { for name, gateway in aws_vpclattice_resource_gateway.this : name => gateway.id }
}

output "gateway_statuses" {
  description = "Map of resource gateway name to its status. ACTIVE means that AWS has finished making or changing it."
  value       = { for name, gateway in aws_vpclattice_resource_gateway.this : name => gateway.status }
}

output "resource_configurations" {
  description = "Map of resource configuration name to the full resource, children included."
  value       = local.built_configurations
}

output "resource_gateways" {
  description = "Map of resource gateway name to the full resource gateway resource."
  value       = aws_vpclattice_resource_gateway.this
}
