variable "project" {
  description = "Project name used as a prefix for resources"
  type        = string
  default     = "devops-assessment"
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"
}

variable "github_org" {
  description = "GitHub organisation or user"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name"
  type        = string
  default     = "devops-assessment"
}

variable "apply_environments" {
  description = "GitHub Environments that may run terraform apply"
  type        = list(string)
  default     = ["dev", "prod"]
}

variable "ecr_repositories" {
  description = "Container repositories to create"
  type        = list(string)
  default     = ["sample-app"]
}
