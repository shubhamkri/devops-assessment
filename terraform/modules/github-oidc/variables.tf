variable "name_prefix" {
  description = "Prefix for IAM role names"
  type        = string
}

variable "github_org" {
  description = "GitHub organisation or user that owns the repository"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name"
  type        = string
}

variable "create_oidc_provider" {
  description = "Create the GitHub OIDC provider (only one can exist per AWS account)"
  type        = bool
  default     = true
}

variable "state_bucket_arn" {
  description = "ARN of the Terraform state bucket"
  type        = string
}

variable "state_kms_key_arn" {
  description = "ARN of the KMS key encrypting the state bucket"
  type        = string
}

variable "apply_environments" {
  description = "GitHub Environments allowed to assume the apply role"
  type        = list(string)
  default     = ["dev", "prod"]
}

variable "apply_policy_arns" {
  description = "Managed policies attached to the apply role. Narrow these down for real accounts."
  type        = list(string)
  default     = ["arn:aws:iam::aws:policy/AdministratorAccess"]
}

variable "apply_permissions_boundary_arn" {
  description = "Optional permissions boundary for the apply role"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "ecr_repository_arns" {
  description = "ECR repositories the CI pipeline may push to"
  type        = list(string)
}

variable "ecr_kms_key_arn" {
  description = "KMS key encrypting the ECR repositories"
  type        = string
}
