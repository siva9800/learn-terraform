# BEFORE: every value is typed into the code.
# Builds: VPC, public subnet, private subnet, security group, EC2 (in the private subnet).
#
# Problems:
#   - For prod you copy this file and change "dev" to "prod" in 6 places. Miss one
#     and a prod resource is named dev.
#   - Nothing stops someone typing a costly instance size.
#   - After apply you open the console to find the IDs and the server's IP.
#
# The after/ folder fixes all three with variables, locals and outputs.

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

# Latest Amazon Linux 2023 image (data block, Day 2)
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"

  tags = {
    Name = "te-kart-dev-vpc"
  }
}

resource "aws_subnet" "public" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.1.0/24"

  tags = {
    Name = "te-kart-dev-public-subnet"
  }
}

resource "aws_subnet" "private" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.2.0/24"

  tags = {
    Name = "te-kart-dev-private-subnet"
  }
}

resource "aws_security_group" "app" {
  name   = "te-kart-dev-sg"
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "te-kart-dev-sg"
  }
}

# The server goes in the private subnet: private IP only, no public IP
resource "aws_instance" "app" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.app.id]

  tags = {
    Name = "te-kart-dev-ec2"
  }
}
