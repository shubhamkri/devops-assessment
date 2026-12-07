output "oidc_provider_arn" {
  description = "ARN of the GitHub OIDC provider"
  value       = local.provider_id
}

output "terraform_plan_role_arn" {
  description = "Role assumed by GitHub Actions for terraform plan"
  value       = aws_iam_role.terraform_plan.arn
}

output "terraform_apply_role_arn" {
  description = "Role assumed by GitHub Actions for terraform apply"
  value       = aws_iam_role.terraform_apply.arn
}

output "ecr_push_role_arn" {
  description = "Role assumed by GitHub Actions to push images"
  value       = aws_iam_role.ecr_push.arn
}
