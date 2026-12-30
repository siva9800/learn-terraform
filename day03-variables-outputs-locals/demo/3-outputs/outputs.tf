# OUTPUTS = WHAT YOU GET BACK after apply.
# Ask: "What do I need after apply without opening the console?"
# Read them again any time: terraform output   or   terraform output -raw vpc_id

output "vpc_id" {
  description = "ID of the te-kart VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "ID of the public subnet"
  value       = aws_subnet.public.id
}

output "private_subnet_id" {
  description = "ID of the private subnet, where the server is"
  value       = aws_subnet.private.id
}

output "instance_id" {
  description = "ID of the app server"
  value       = aws_instance.app.id
}

output "instance_private_ip" {
  description = "Private IP of the app server (it has no public IP: it is in the private subnet)"
  value       = aws_instance.app.private_ip
}
