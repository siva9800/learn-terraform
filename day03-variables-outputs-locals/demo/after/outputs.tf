# OUTPUTS: what Terraform prints after apply (fixes PROBLEM 4).
# Read them again any time with: terraform output   or   terraform output public_ip

output "instance_id" {
  description = "ID of the web server"
  value       = aws_instance.web.id
}

output "public_ip" {
  description = "Public IP of the web server"
  value       = aws_instance.web.public_ip
}

output "bucket_name" {
  description = "Full name of the S3 bucket that was created"
  value       = aws_s3_bucket.assets.bucket
}

output "ami_id" {
  description = "The AMI the data block found"
  value       = data.aws_ami.amazon_linux.id
}
