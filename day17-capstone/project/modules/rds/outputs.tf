# modules/rds/outputs.tf
output "db_endpoint" {
  description = "Database endpoint"
  value       = aws_db_instance.main.endpoint
}

output "db_name" {
  description = "Database name"
  value       = aws_db_instance.main.db_name
}

output "db_arn" {
  description = "Database ARN"
  value       = aws_db_instance.main.arn
}

output "master_user_secret_arn" {
  description = "ARN of the Secrets Manager secret that holds the master password"
  value       = one(aws_db_instance.main.master_user_secret[*].secret_arn)
}
