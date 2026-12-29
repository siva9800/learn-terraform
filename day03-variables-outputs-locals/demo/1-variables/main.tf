# STEP 1: VARIABLES. The values that change now come from outside (variables.tf).
# Same code builds dev or prod: terraform plan -var-file="dev.tfvars"
#
# But look at what is left. Count these as you read:
#   "${var.project}-${var.environment}"   typed 6 times
#   80                                    typed 2 times (and it is NOT an input:
#                                         the web port is 80 in dev and prod alike)
#
# Step 2 works these out ONCE, with LOCALS.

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
  name        = "${var.project}-${var.environment}-web-sg"
  description = "Allow HTTP to the web server"

  tags = {
    Name = "${var.project}-${var.environment}-web-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.web.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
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
    echo "<h1>${var.project}-${var.environment} web server</h1>" > /usr/share/nginx/html/index.html
    systemctl enable --now nginx
  EOT

  tags = {
    Name = "${var.project}-${var.environment}-web"
  }
}

resource "aws_s3_bucket" "assets" {
  bucket = "${var.project}-${var.environment}-assets-${var.bucket_suffix}"

  tags = {
    Name = "${var.project}-${var.environment}-assets"
  }
}
