# STEP 1: leave this file as it is. The first apply keeps state on your laptop
# (terraform.tfstate in this folder), because the bucket does not exist yet.
#
# STEP 2: after the first apply, replace this whole file with the backend block
# that Terraform printed for you:
#
#     terraform output -raw backend_block > backend.tf
#
# then move the state into the bucket:
#
#     terraform init -migrate-state
#
# The block will look like this, with your own bucket name:
#
# terraform {
#   backend "s3" {
#     bucket       = "te-kart-tfstate-123456789012"
#     key          = "bootstrap/terraform.tfstate"
#     region       = "us-east-1"
#     encrypt      = true
#     use_lockfile = true
#   }
# }
