# Copy this name into backend.tf in step 2.
output "bucket_name" {
  description = "Name of the state bucket. Every project's backend block points here."
  value       = aws_s3_bucket.state.bucket
}
