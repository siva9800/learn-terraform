# Day 2 demo: your first Terraform code.
# One EC2 instance and one S3 bucket, everything written directly in the code.
# Day 3 shows the problems with writing values like this, and how to fix them.

# 1. terraform block: which Terraform and which provider to download (terraform init)
terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws" # spelled h-a-s-h-i-c-o-r-p, a typo here fails terraform init
      version = "~> 6.0"        # any 6.x, never 7.0
    }
  }
}

# 2. provider block: configure the provider that init downloaded
provider "aws" {
  region = "us-east-1"

  # Every resource made by this provider gets these tags
  default_tags {
    tags = {
      Project     = "te-kart"
      Environment = "dev"
      ManagedBy   = "terraform"
    }
  }
}

# 3. data block: READ something that already exists in AWS.
# AMI IDs differ per region and change when AWS publishes a new image,
# so we look up the latest Amazon Linux 2023 image instead of pasting an ID.
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  # Without this filter, "most recent image owned by Amazon" could be any
  # Amazon image (Windows, a GPU image, an EKS node). Always narrow it down.
  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# 4. resource blocks: CREATE things.
# resource "<resource type>" "<local name>" { arguments }
resource "aws_instance" "web_server" {
  ami           = data.aws_ami.amazon_linux.id # a reference: <block type>.<type>.<name>.<attribute>
  instance_type = "t3.micro"

  tags = {
    Name = "te-kart-dev-web" # the name you see in the EC2 console
  }
}

resource "aws_s3_bucket" "bucket1" {
  # The argument is "bucket", not "name". terraform validate catches this.
  # Bucket names are global across all AWS accounts: change the number to your own.
  bucket = "te-kart-dev-demo-98534214"
}
