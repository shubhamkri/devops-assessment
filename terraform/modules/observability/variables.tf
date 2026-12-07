variable "name" {
  description = "Name prefix"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster that runs Loki"
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key for bucket encryption"
  type        = string
}

variable "log_retention_days" {
  description = "How long logs are kept in S3"
  type        = number
  default     = 90
}

variable "force_destroy" {
  description = "Allow deleting a non-empty bucket (dev only)"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}
