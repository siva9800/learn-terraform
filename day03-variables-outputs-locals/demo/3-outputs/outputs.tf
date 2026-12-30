# OUTPUTS = WHAT YOU GET BACK after apply.
# Read them again any time: terraform output   or   terraform output -raw vpc_id

output "vpc_id" {
  description = "ID of the te-kart VPC"
  value       = aws_vpc.main.id
}

output "instance_id" {
  description = "ID of the app server"
  value       = aws_instance.app.id
}

output "instance_private_ip" {
  description = "Private IP of the app server (no public IP: it is in the private subnet)"
  value       = aws_instance.app.private_ip
}
