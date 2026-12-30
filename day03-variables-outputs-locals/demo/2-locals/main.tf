# STEP 2: LOCALS. The prefix and the port are worked out once, in locals.tf.
# Want names like "dev-te-kart-vpc" instead? Change one line in locals.tf.
# Nothing in this file changes.
#
# Variables (var.)   = what you give from outside.
# Locals    (local.) = what the code works out for itself.
#
# Still missing: after apply you open the AWS console to find the VPC ID and
# the server's private IP. Step 3 prints them, with OUTPUTS.

# Data blocks READ from AWS (Day 2)

# Latest Amazon Linux 2023 image
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# Availability zones that are up in this region; we use the first one
data "aws_availability_zones" "available" {
  state = "available"
}

# ---------------- Network ----------------

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true

  tags = {
    Name = "${local.name_prefix}-vpc"
  }
}

# Public subnet: has a route to the internet gateway
resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.public_subnet_cidr
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name = "${local.name_prefix}-public-subnet"
  }
}

# Private subnet: no route to the internet, nothing outside the VPC can reach it
resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidr
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name = "${local.name_prefix}-private-subnet"
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${local.name_prefix}-igw"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${local.name_prefix}-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# The private subnet keeps the VPC's main route table, which only routes inside the VPC.

# ---------------- Server ----------------

resource "aws_security_group" "app" {
  name        = "${local.name_prefix}-sg"
  description = "App server: allow the app port from inside the VPC only"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${local.name_prefix}-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "app" {
  security_group_id = aws_security_group.app.id
  cidr_ipv4         = aws_vpc.main.cidr_block # only from inside our own VPC
  from_port         = local.app_port
  to_port           = local.app_port
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.app.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# The server sits in the PRIVATE subnet: it gets a private IP only, no public IP
resource "aws_instance" "app" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.app.id]

  tags = {
    Name = "${local.name_prefix}-ec2"
  }
}
