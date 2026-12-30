# STEP 0: BEFORE. Every value is typed into the code.
#
# It builds the te-kart network and one app server:
#   VPC, public subnet, private subnet, internet gateway, public route table,
#   security group, and an EC2 instance in the PRIVATE subnet.
#
# Read it as a team that must run it for dev AND prod:
#   - For prod you copy this file and change "dev" to "prod" in 8 places,
#     and the network ranges too. Miss one and prod is named or wired wrong.
#   - Nothing stops someone typing a costly instance size.
#   - After apply you open the console to find the IDs and the server's IP.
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
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true

  tags = {
    Name = "te-kart-dev-vpc"
  }
}

# Public subnet: has a route to the internet gateway
resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.1.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name = "te-kart-dev-public-subnet"
  }
}

# Private subnet: no route to the internet, nothing outside the VPC can reach it
resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.2.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name = "te-kart-dev-private-subnet"
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "te-kart-dev-igw"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "te-kart-dev-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# The private subnet keeps the VPC's main route table, which only routes inside the VPC.

# ---------------- Server ----------------

resource "aws_security_group" "app" {
  name        = "te-kart-dev-sg"
  description = "App server: allow the app port from inside the VPC only"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "te-kart-dev-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "app" {
  security_group_id = aws_security_group.app.id
  cidr_ipv4         = aws_vpc.main.cidr_block # only from inside our own VPC
  from_port         = 80
  to_port           = 80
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
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.app.id]

  tags = {
    Name = "te-kart-dev-ec2"
  }
}
