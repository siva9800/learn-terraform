# LOCALS: values we work out ONCE inside the code and reuse everywhere.
# Use one with local.<name>. Nobody can set a local from outside; that is what
# variables are for.

locals {
  # "te-kart-dev" or "te-kart-prod": built from two variables, typed nowhere else
  name_prefix = "${var.project}-${var.environment}"

  # One copy of the tags, used by the provider's default_tags (fixes PROBLEM 3)
  common_tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}
