output "cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint"
  value       = module.eks.cluster_endpoint
}

output "kubeconfig_command" {
  description = "Command to configure kubectl"
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "rds_endpoint" {
  description = "PostgreSQL hostname (goes into Helm values)"
  value       = module.rds.endpoint
}

output "rds_secret_arn" {
  description = "Secrets Manager ARN with DB credentials (read by External Secrets)"
  value       = module.rds.master_user_secret_arn
}

output "loki_bucket_name" {
  description = "S3 bucket for Loki"
  value       = module.observability.loki_bucket_name
}

output "waf_acl_arn" {
  description = "WAF ACL ARN (goes into the Ingress annotation)"
  value       = aws_wafv2_web_acl.alb.arn
}

output "github_deploy_role_arn" {
  description = "Set as AWS_DEPLOY_ROLE_ARN in the GitHub Environment"
  value       = aws_iam_role.github_deploy.arn
}

output "alertmanager_secret_name" {
  description = "Secrets Manager secret for Alertmanager/Grafana credentials"
  value       = aws_secretsmanager_secret.alertmanager.name
}

output "region" {
  description = "AWS region"
  value       = var.region
}
