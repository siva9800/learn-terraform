# AFTER: the same five resources as before/main.tf, with nothing typed in twice.
#   var.instance_type   comes from variables.tf (value from dev.tfvars or prod.tfvars)
#   local.name_prefix   comes from the locals block below (built from var.project and var.environment)
#   what to print after apply is in outputs.tf

# Latest Amazon Linux 2023 image (data block, Day 2)
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# LOCALS = WORKED OUT INSIDE THE CODE. Nobody passes these in.
# Ask: "Is this built from other values?"  Yes -> it is a local.
# The block is called "locals"; you use one as "local.<name>".
locals {
  # Built from two variables. Written once here, used 6 times below.
  # Change the naming rule here and every resource follows.
  name_prefix = "${var.project}-${var.environment}" # "te-kart-dev" or "te-kart-prod"
}

resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"

  tags = {
    Name = "${local.name_prefix}-vpc"
  }
}

resource "aws_subnet" "public" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.1.0/24"

  tags = {
    Name = "${local.name_prefix}-public-subnet"
  }
}

resource "aws_subnet" "private" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.2.0/24"

  tags = {
    Name = "${local.name_prefix}-private-subnet"
  }
}

resource "aws_security_group" "app" {
  name   = "${local.name_prefix}-sg"
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${local.name_prefix}-sg"
  }
}

# The server goes in the private subnet: private IP only, no public IP
resource "aws_instance" "app" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.app.id]

  tags = {
    Name = "${local.name_prefix}-ec2"
  }
}
