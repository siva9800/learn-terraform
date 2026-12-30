# STEP 1: VARIABLES. The values that change now come from outside (variables.tf).
# Same code builds dev or prod: terraform plan -var-file="dev.tfvars"
#
# But count this as you read:   "${var.project}-${var.environment}"   typed 6 times.
# Imagine 100 resources. Step 2 writes it ONCE, with a LOCAL.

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
    Name = "${var.project}-${var.environment}-vpc"
  }
}

resource "aws_subnet" "public" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.1.0/24"

  tags = {
    Name = "${var.project}-${var.environment}-public-subnet"
  }
}

resource "aws_subnet" "private" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.2.0/24"

  tags = {
    Name = "${var.project}-${var.environment}-private-subnet"
  }
}

resource "aws_security_group" "app" {
  name   = "${var.project}-${var.environment}-sg"
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project}-${var.environment}-sg"
  }
}

# The server goes in the private subnet: private IP only, no public IP
resource "aws_instance" "app" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.app.id]

  tags = {
    Name = "${var.project}-${var.environment}-ec2"
  }
}
