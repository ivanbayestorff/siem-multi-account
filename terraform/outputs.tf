output "wazuh_instance_id" {
  description = "Instance ID of the Wazuh instance"
  value       = module.wazuh_server.instance_id
}

output "development_instance_id" {
  description = "Instance ID of the development Wazuh instance"
  value       = module.agent_development.instance_id
}

output "production_instance_id" {
  description = "Instance ID of the production Wazuh instance"
  value       = module.agent_production.instance_id
}

output "admin_password_parameter" {
  description = "SSM parameter name for the admin password"
  value       = module.wazuh_server.admin_password_parameter
}
