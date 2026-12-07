output "loki_bucket_name" {
  description = "S3 bucket for Loki chunks/index"
  value       = aws_s3_bucket.loki.bucket
}

output "loki_role_arn" {
  description = "IAM role used by Loki through Pod Identity"
  value       = module.loki_pod_identity.iam_role_arn
}
