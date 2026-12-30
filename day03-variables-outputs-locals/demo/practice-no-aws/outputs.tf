# OUTPUTS = WHAT YOU GET BACK. Shown after apply, and again with: terraform output

output "name_prefix" {
  description = "Start of every resource name"
  value       = local.name_prefix
}

output "instance_type" {
  description = "Server size picked for this environment"
  value       = local.instance_type
}

output "allowed_ports" {
  description = "A list output"
  value       = var.allowed_ports
}

output "summary" {
  description = "One line built from variables and locals"
  value       = "${local.name_prefix}: ${var.server_count} x ${local.instance_type}, backups ${local.backups_on ? "on" : "off"}"
}

# An output that shows a sensitive value must say sensitive = true as well.
output "db_password" {
  description = "Hidden on screen. terraform output -raw db_password still prints it."
  value       = var.db_password
  sensitive   = true
}
