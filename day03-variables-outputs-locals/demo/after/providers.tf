provider "aws" {
  region = var.region # a teammate in Europe changes a value, not the code

  # Every resource this provider creates gets the common tags automatically
  default_tags {
    tags = local.common_tags
  }
}
