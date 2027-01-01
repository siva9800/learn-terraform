# Partial backend block: everything except the bucket name.
# The bucket name is given at init time, the same way a pipeline does it:
#
#     terraform init -backend-config="bucket=te-kart-tfstate-123456789012"
#
# Variables cannot be used in a backend block (Terraform reads it before any
# variable has a value), so -backend-config is how you keep names out of the code.
terraform {
  backend "s3" {
    key          = "te-kart/dev/app.tfstate" # one key per project and environment
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true # lock file next to the state, in the same bucket
  }
}
