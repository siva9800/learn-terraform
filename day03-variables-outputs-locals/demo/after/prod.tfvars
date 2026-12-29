# Values for the prod environment. Same code, different values:
#   terraform plan -var-file="prod.tfvars"
environment   = "prod"
instance_type = "t3.small"
