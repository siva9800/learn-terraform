# BOOTSTRAP: creates the S3 bucket that stores Terraform state for every other project.
# Run once by a person with admin rights. After that its own state lives in the bucket too.

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Purpose   = "terraform-state"
    }
  }
}

# Who am I? Gives the account ID, used to make the bucket name unique.
data "aws_caller_identity" "current" {}

locals {
  # Bucket names are global across all AWS accounts, so add the account ID.
  bucket_name = "${var.project}-tfstate-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket" "state" {
  bucket        = local.bucket_name
  force_destroy = var.force_destroy
}

# Keep every old copy of every state file. A bad apply can be rolled back.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Encrypt state at rest. State can hold passwords and keys.
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# New buckets already block public access. Writing it here keeps it that way,
# and Terraform will put it back if someone switches it off in the console.
resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
