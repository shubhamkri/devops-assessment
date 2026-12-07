variable "name" {
  description = "Identifier for the DB instance"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "db_subnet_group_name" {
  description = "DB subnet group (isolated database subnets)"
  type        = string
}

variable "allowed_security_group_ids" {
  description = "Security groups allowed to connect on 5432"
  type        = list(string)
}

variable "kms_key_arn" {
  description = "KMS key for storage, secret and Performance Insights"
  type        = string
}

variable "engine_major_version" {
  description = "PostgreSQL major version"
  type        = string
  default     = "17"
}

variable "instance_class" {
  description = "Instance class"
  type        = string
  default     = "db.t4g.medium"
}

variable "database_name" {
  description = "Initial database name"
  type        = string
  default     = "app"
}

variable "master_username" {
  description = "Master username (password is managed by RDS)"
  type        = string
  default     = "app_admin"
}

variable "allocated_storage" {
  description = "Initial storage in GiB"
  type        = number
  default     = 20
}

variable "max_allocated_storage" {
  description = "Storage autoscaling ceiling in GiB"
  type        = number
  default     = 100
}

variable "multi_az" {
  description = "Run a synchronous standby in another AZ"
  type        = bool
  default     = true
}

variable "backup_retention_days" {
  description = "Automated backup retention"
  type        = number
  default     = 7
}

variable "deletion_protection" {
  description = "Prevent accidental deletion (also forces a final snapshot)"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}
