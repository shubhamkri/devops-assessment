output "state_bucket" {
  description = "Name of the Terraform state bucket (put it in environments/*/backend.hcl)"
  value       = aws_s3_bucket.state.bucket
}

output "state_kms_key_arn" {
  description = "KMS key used for state encryption"
  value       = aws_kms_key.state.arn
}

output "github_oidc_provider_arn" {
  description = "GitHub OIDC provider ARN"
  value       = module.github_oidc.oidc_provider_arn
}

output "terraform_plan_role_arn" {
  description = "Set as AWS_TERRAFORM_PLAN_ROLE_ARN repository variable"
  value       = module.github_oidc.terraform_plan_role_arn
}

output "terraform_apply_role_arn" {
  description = "Set as AWS_TERRAFORM_APPLY_ROLE_ARN repository variable"
  value       = module.github_oidc.terraform_apply_role_arn
}

output "ecr_repository_urls" {
  description = "Set ECR_REGISTRY repository variable from this"
  value       = module.ecr.repository_urls
}

output "ecr_push_role_arn" {
  description = "Set as AWS_ECR_PUSH_ROLE_ARN repository variable"
  value       = module.github_oidc.ecr_push_role_arn
}
