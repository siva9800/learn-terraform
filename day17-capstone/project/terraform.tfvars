# terraform.tfvars - values for the dev environment.
# This file holds no secrets, so it is safe to commit (Day 11).
aws_region         = "us-east-1"
project_name       = "myapp"
environment        = "dev"
vpc_cidr           = "10.0.0.0/16"
availability_zones = ["us-east-1a", "us-east-1b"]

your_ip = "203.0.113.25/32" # replace with YOUR public IP, e.g. curl ifconfig.me

key_name = "my-key" # replace with the name of an EC2 key pair you created

# EC2 - main.tf looks up the latest Amazon Linux 2023 AMI automatically.
frontend_instance_type = "t3.micro"
backend_instance_type  = "t3.micro"

# RDS - no password here. RDS creates it and keeps it in Secrets Manager.
db_name              = "appdb"
db_username          = "admin"
db_instance_class    = "db.t4g.micro"
db_allocated_storage = 20
db_engine            = "mysql"
db_engine_version    = "8.4"
db_multi_az          = false
