output "endpoint" {
  description = "Hostname of the DB instance"
  value       = aws_db_instance.this.address
}

output "port" {
  description = "Port of the DB instance"
  value       = aws_db_instance.this.port
}

output "database_name" {
  description = "Initial database name"
  value       = aws_db_instance.this.db_name
}

output "master_user_secret_arn" {
  description = "Secrets Manager secret holding the master credentials"
  value       = aws_db_instance.this.master_user_secret[0].secret_arn
}

output "security_group_id" {
  description = "RDS security group"
  value       = aws_security_group.this.id
}
