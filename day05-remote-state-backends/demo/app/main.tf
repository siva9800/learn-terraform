# APP: a normal project that keeps its state in the bucket from ../bootstrap.
# A VPC and a subnet cost nothing, so you can apply and destroy freely.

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
