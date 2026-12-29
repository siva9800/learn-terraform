# OUTPUTS = WHAT YOU GET BACK after apply.
# Ask: "What do I need after apply without opening the console?"
# Read them again any time: terraform output   or   terraform output -raw website_url

output "website_url" {
  description = "Open this in a browser (give the server a minute or two to install nginx)"
  value       = "http://${aws_instance.web.public_ip}"
}

output "instance_id" {
  description = "ID of the web server"
  value       = aws_instance.web.id
}

output "bucket_name" {
  description = "Full name of the S3 bucket"
  value       = aws_s3_bucket.assets.bucket
}

output "security_group_id" {
  description = "ID of the web security group"
  value       = aws_security_group.web.id
}
