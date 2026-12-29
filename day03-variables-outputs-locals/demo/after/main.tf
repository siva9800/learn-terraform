# The resources are the same as BEFORE. Only the fixed values are gone.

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
  instance_type = var.instance_type

  tags = {
    Name = "${local.name_prefix}-web" # te-kart-dev-web or te-kart-prod-web
  }
}

resource "aws_s3_bucket" "assets" {
  bucket = "${local.name_prefix}-assets-${var.bucket_suffix}"

  tags = {
    Name = "${local.name_prefix}-assets"
  }
}
