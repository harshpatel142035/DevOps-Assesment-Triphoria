output "db_endpoint" {
  value = aws_db_instance.this.address
}

output "db_port" {
  value = aws_db_instance.this.port
}

output "db_identifier" {
  value = aws_db_instance.this.identifier
}

output "secret_arn" {
  description = "Secrets Manager ARN holding the generated DB credentials"
  value       = aws_secretsmanager_secret.db_credentials.arn
}
