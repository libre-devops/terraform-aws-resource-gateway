output "configuration_ids" {
  description = "Map of resource configuration name to id."
  value       = module.resource_gateway.configuration_ids
}

output "gateway_ids" {
  description = "Map of resource gateway name to id."
  value       = module.resource_gateway.gateway_ids
}

output "gateway_statuses" {
  description = "Map of resource gateway name to its status."
  value       = module.resource_gateway.gateway_statuses
}
