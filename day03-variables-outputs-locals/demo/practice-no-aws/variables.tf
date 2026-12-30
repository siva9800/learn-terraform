# VARIABLES = INPUTS. Each one shows a different type or feature.

# string, no default: Terraform asks for it, or reads it from a .tfvars file
variable "environment" {
  type        = string
  description = "Which environment: dev or prod"

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

# string with a default: used when nobody gives a value
variable "project" {
  type        = string
  description = "Project name"
  default     = "te-kart"
}

# number, with a range check
variable "server_count" {
  type        = number
  description = "How many web servers"
  default     = 1

  validation {
    condition     = var.server_count >= 1 && var.server_count <= 3
    error_message = "server_count must be between 1 and 3."
  }
}

# bool: true or false, no quotes
variable "enable_backups" {
  type        = bool
  description = "Take nightly backups in dev too (prod always has them)"
  default     = false
}

# list: an ordered set of values of one type
variable "allowed_ports" {
  type        = list(number)
  description = "Ports the web servers accept"
  default     = [80, 443]
}

# map: look up a value by its key
variable "instance_type_by_env" {
  type        = map(string)
  description = "Server size for each environment"
  default = {
    dev  = "t3.micro"
    prod = "t3.small"
  }
}

# sensitive: Terraform hides it on screen. Never write a real password in a file:
# set it in the shell instead (see README), and Terraform reads TF_VAR_db_password.
variable "db_password" {
  type        = string
  description = "Database password"
  sensitive   = true
}
