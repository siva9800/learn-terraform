# VARIABLES = INPUTS. The person running Terraform decides these values.
# Ask: "Would this be different for dev and prod?"  Yes -> it is a variable.
# Use one in code as: var.<name>

variable "region" {
  type        = string
  description = "AWS region to create everything in"
  default     = "us-east-1"
}

variable "project" {
  type        = string
  description = "Project name, the first part of every resource name"
  default     = "te-kart"
}

variable "environment" {
  type        = string
  description = "Which environment to build: dev or prod"
  # No default: Terraform will not guess. It asks, or reads dev.tfvars / prod.tfvars.

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "vpc_cidr" {
  type        = string
  description = "IP range for the whole VPC"
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  type        = string
  description = "IP range for the public subnet (inside vpc_cidr)"
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  type        = string
  description = "IP range for the private subnet (inside vpc_cidr)"
  default     = "10.0.2.0/24"
}

variable "instance_type" {
  type        = string
  description = "EC2 size for the app server"
  default     = "t3.micro"

  # A costly size is rejected at plan time, before anything is created.
  validation {
    condition     = contains(["t3.micro", "t3.small"], var.instance_type)
    error_message = "Only t3.micro or t3.small are allowed in this course, to keep the bill small."
  }
}
