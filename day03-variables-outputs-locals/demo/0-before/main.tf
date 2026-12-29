# STEP 0: BEFORE. Every value is typed into the code.
# It creates a small website: a security group, an EC2 web server and an S3 bucket.
#
# Read it as a team that must run it for dev AND prod:
#   - For prod you copy this file and change "dev" to "prod" in many places.
#   - Nothing stops someone typing a costly instance size.
#   - The bucket name clashes for the next person (bucket names are global).
#   - After apply you open the console to find the server's IP.
#
# Step 1 fixes the values that change, with VARIABLES.

terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = "te-kart"
      Environment = "dev"
      ManagedBy   = "terraform"
    }
  }
}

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
  name        = "te-kart-dev-web-sg"
  description = "Allow HTTP to the web server"

  tags = {
    Name = "te-kart-dev-web-sg"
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
  ip_protocol       = "-1" # all traffic out, so the server can install nginx
}

resource "aws_instance" "web" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = "t3.micro"
  vpc_security_group_ids = [aws_security_group.web.id]

  # Runs once at first boot: install nginx and write a one-line web page
  user_data = <<-EOT
    #!/bin/bash
    dnf install -y nginx
    echo "<h1>te-kart-dev web server</h1>" > /usr/share/nginx/html/index.html
    systemctl enable --now nginx
  EOT

  tags = {
    Name = "te-kart-dev-web"
  }
}

resource "aws_s3_bucket" "assets" {
  bucket = "te-kart-dev-assets-98534214"

  tags = {
    Name = "te-kart-dev-assets"
  }
}
