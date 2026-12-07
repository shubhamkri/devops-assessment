# --- identity -----------------------------------------------------------------
variable "project" {
  description = "Project name"
  type        = string
  default     = "devops-assessment"
}

variable "environment" {
  description = "Environment name (dev, prod)"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod."
  }
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "allowed_account_ids" {
  description = "AWS account IDs this stack may be applied to"
  type        = list(string)
}

variable "github_org" {
  description = "GitHub organisation/user owning the repo"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name"
  type        = string
}

variable "ecr_repository" {
  description = "ECR repository (created by bootstrap) the deploy role may read"
  type        = string
  default     = "sample-app"
}

variable "extra_tags" {
  description = "Additional tags (cost centre, owner, ...)"
  type        = map(string)
  default     = {}
}

# --- network ------------------------------------------------------------------
variable "vpc_cidr" {
  description = "VPC CIDR"
  type        = string
}

variable "az_count" {
  description = "Availability zones"
  type        = number
  default     = 3
}

variable "single_nat_gateway" {
  description = "Single shared NAT gateway (dev cost saving)"
  type        = bool
  default     = false
}

# --- eks ----------------------------------------------------------------------
variable "kubernetes_version" {
  description = "EKS version"
  type        = string
  default     = "1.35"
}

variable "eks_endpoint_public_access" {
  description = "Expose the Kubernetes API endpoint publicly"
  type        = bool
  default     = true
}

variable "eks_endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the public Kubernetes API"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "eks_admin_role_arns" {
  description = "IAM roles with cluster-admin (platform team SSO role)"
  type        = list(string)
  default     = []
}

variable "node_groups" {
  description = "Managed node groups"
  type = map(object({
    instance_types = list(string)
    capacity_type  = optional(string, "ON_DEMAND")
    min_size       = number
    max_size       = number
    desired_size   = number
    disk_size      = optional(number, 50)
    labels         = optional(map(string), {})
  }))
}

# --- database -----------------------------------------------------------------
variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t4g.medium"
}

variable "db_multi_az" {
  description = "Multi-AZ RDS"
  type        = bool
  default     = true
}

variable "db_backup_retention_days" {
  description = "RDS automated backup retention"
  type        = number
  default     = 7
}

# --- misc ---------------------------------------------------------------------
variable "deletion_protection" {
  description = "Protect stateful resources from deletion"
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "Application log retention in Loki/S3"
  type        = number
  default     = 90
}

variable "waf_rate_limit_per_5min" {
  description = "Max requests per client IP per 5 minutes"
  type        = number
  default     = 2000
}
