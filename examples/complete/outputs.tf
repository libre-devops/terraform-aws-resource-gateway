output "configuration_arns" {
  description = "Map of resource configuration name to ARN. Sensitive, because an ARN has the account id in it."
  value       = module.resource_gateway.configuration_arns
  sensitive   = true
}

output "configuration_ids" {
  description = "Map of resource configuration name to id."
  value       = module.resource_gateway.configuration_ids
}

output "endpoint_dns_names" {
  description = "DNS names that reach the private endpoint from the consumer VPC."
  value       = flatten([for association in data.aws_vpc_endpoint_associations.azure.associations : [for entry in association.dns_entry : entry.dns_name]])
}

output "gateway_ids" {
  description = "Map of resource gateway name to id."
  value       = module.resource_gateway.gateway_ids
}

output "gateway_statuses" {
  description = "Map of resource gateway name to its status."
  value       = module.resource_gateway.gateway_statuses
}
