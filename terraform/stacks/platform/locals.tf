locals {
  name = "${var.project}-${var.environment}"

  tags = merge(var.extra_tags, {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "terraform"
    Repository  = "${var.github_org}/${var.github_repo}"
  })
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
