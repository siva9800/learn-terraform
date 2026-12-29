# BEFORE: the Day 2 code, with every value typed straight into the file.
# It works. Now read it as a team that has to run it for dev AND prod.
#
# PROBLEM 1  Same code for dev and prod?
#            Every value is fixed. For prod you copy this file to main-prod.tf and
#            edit it. Two copies drift apart, a fix in one is missed in the other.
#
# PROBLEM 2  Nothing stops an expensive mistake.
#            Change "t3.micro" to a GPU size by mistake and Terraform creates it.
#
# PROBLEM 3  The same text is typed again and again.
#            "te-kart", "dev" and the tags appear many times. Rename the project
#            and you must find every copy.
#
# PROBLEM 4  After apply you still open the console.
#            You need the server's public IP and the bucket name. Terraform knows
#            them, but this code never prints them.
#
# PROBLEM 5  Two people cannot run the same code.
#            S3 bucket names are unique across every AWS account in the world.
#            A second student running this file gets "BucketAlreadyExists".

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
  region = "us-east-1" # fixed: a teammate in Europe must edit the code
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

resource "aws_instance" "web" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro" # fixed size, and no guard on what someone types here

  tags = {
    Name        = "te-kart-dev-web" # project and environment typed again
    Project     = "te-kart"
    Environment = "dev"
    ManagedBy   = "terraform"
  }
}

resource "aws_s3_bucket" "assets" {
  bucket = "te-kart-dev-assets-98534214" # fixed: clashes for the next person

  tags = {
    Name        = "te-kart-dev-assets" # and again
    Project     = "te-kart"
    Environment = "dev"
    ManagedBy   = "terraform"
  }
}

# No outputs: after apply, go to the console to find the IP and bucket name.
