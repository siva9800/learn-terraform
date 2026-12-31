# LOCALS = WORKED OUT INSIDE THE CODE. Nobody types these; Terraform builds them.

locals {
  # Joined from two variables: "te-kart-dev" or "te-kart-prod"
  name_prefix = "${var.project}-${var.environment}"

  # Looked up in a map with a variable as the key
  instance_type = var.instance_type_by_env[var.environment]

  # A true/false answer worked out from a variable
  is_prod = var.environment == "prod"

  # Built from a local and a variable: prod always has backups
  backups_on = local.is_prod || var.enable_backups
}
