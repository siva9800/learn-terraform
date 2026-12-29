# INPUT VARIABLES: the values that change between runs, pulled out of the code.
# Use one with var.<name>. Give values in dev.tfvars / prod.tfvars, with -var,
# or let Terraform ask you (a variable with no default is required).

variable "region" {
  type        = string
  description = "AWS region to create everything in"
  default     = "us-east-1"
}

variable "project" {
  type        = string
  description = "Project name, used in names and tags. Lowercase, because S3 bucket names must be lowercase."
  default     = "te-kart"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.project))
    error_message = "project must use lowercase letters, numbers and dashes, and start with a letter."
  }
}

variable "environment" {
  type        = string
  description = "Which environment this run builds: dev or prod"
  # No default: Terraform refuses to guess. It asks, or reads it from a .tfvars file.

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "instance_type" {
  type        = string
  description = "EC2 size for the web server"
  default     = "t3.micro"

  # Fixes PROBLEM 2: a GPU or large size is rejected at plan time, before AWS bills anything.
  validation {
    condition     = contains(["t3.micro", "t3.small"], var.instance_type)
    error_message = "Only t3.micro or t3.small are allowed in this course, to keep the bill small."
  }
}

variable "bucket_suffix" {
  type        = string
  description = "Your own short code (your initials and a few digits) so your bucket name does not clash with anyone else's"
  # No default on purpose: every student must give their own (PROBLEM 5).

  validation {
    condition     = can(regex("^[a-z0-9]{4,12}$", var.bucket_suffix))
    error_message = "bucket_suffix must be 4 to 12 lowercase letters or numbers."
  }
}
