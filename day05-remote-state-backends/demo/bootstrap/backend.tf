# STEP 1: keep this block commented out and run terraform apply.
# The bucket does not exist yet, so the state file is created on your laptop:
# terraform.tfstate in this folder.
#
# STEP 2: after apply, remove the # in front of the block below, put in your
# bucket name (terraform output bucket_name), and run:
#
#     terraform init -migrate-state
#
# Terraform copies the local state file into the bucket.

# terraform {
#   backend "s3" {
#     bucket       = "te-kart-tfstate-123456789012" # your bucket name
#     key          = "bootstrap/terraform.tfstate"
#     region       = "us-east-1"
#     encrypt      = true
#     use_lockfile = true
#   }
# }
