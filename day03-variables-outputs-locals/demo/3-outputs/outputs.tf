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

# An output can be built from other values, not only copied from one attribute.
# Click this link after apply to open the server's page in the AWS console.
output "instance_console_url" {
  description = "Link to the app server in the EC2 console"
  value       = "https://${var.region}.console.aws.amazon.com/ec2/home?region=${var.region}#InstanceDetails:instanceId=${aws_instance.app.id}"
}

# A local can be an output too: handy to check the names before you apply.
output "name_prefix" {
  description = "Start of every resource name"
  value       = local.name_prefix
}
