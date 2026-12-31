output "bucket_name" {
  description = "Name of the state bucket. Every project's backend block points here."
  value       = aws_s3_bucket.state.bucket
}

# Step 2 uses this: terraform output -raw backend_block > backend.tf
output "backend_block" {
  description = "Backend block for this bootstrap folder, ready to save as backend.tf"
  value       = <<-EOT
    terraform {
      backend "s3" {
        bucket       = "${aws_s3_bucket.state.bucket}"
        key          = "bootstrap/terraform.tfstate"
        region       = "${var.region}"
        encrypt      = true
        use_lockfile = true
      }
    }
  EOT
}
