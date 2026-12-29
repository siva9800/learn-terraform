# STEP 2: LOCALS. The prefix and the port are worked out once, in locals.tf.
# Want names like "dev-te-kart" instead? Change one line in locals.tf.
# Nothing in this file changes.
#
# Variables (var.) = what you give from outside.
# Locals    (local.) = what the code works out for itself.
#
# What is still missing: after apply you open the AWS console to find the
# server's IP and the bucket name. Step 3 prints them, with OUTPUTS.

# Look up the latest Amazon Linux 2023 image (Day 2)
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

resource "aws_security_group" "web" {
  name        = "${local.name_prefix}-web-sg"
  description = "Allow HTTP to the web server"

  tags = {
    Name = "${local.name_prefix}-web-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.web.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = local.web_port
  to_port           = local.web_port
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.web.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_instance" "web" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = var.instance_type
  vpc_security_group_ids = [aws_security_group.web.id]

  user_data = <<-EOT
    #!/bin/bash
    dnf install -y nginx
    echo "<h1>${local.name_prefix} web server</h1>" > /usr/share/nginx/html/index.html
    systemctl enable --now nginx
  EOT

  tags = {
    Name = "${local.name_prefix}-web"
  }
}

resource "aws_s3_bucket" "assets" {
  bucket = "${local.name_prefix}-assets-${var.bucket_suffix}"

  tags = {
    Name = "${local.name_prefix}-assets"
  }
}
