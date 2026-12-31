# backend.tf
# Remote state in S3 with native locking (Day 5).
# The bucket name is left out on purpose, so this file works for anyone.
# Pass your own bucket when you run init:
#   terraform init -backend-config="bucket=YOUR-STATE-BUCKET"
terraform {
  backend "s3" {
    key          = "capstone/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true # encrypt the state object at rest
    use_lockfile = true # S3 native locking, no DynamoDB table
  }
}
