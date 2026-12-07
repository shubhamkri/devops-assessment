###############################################################################
# Platform stack: everything one environment needs.
# The same code is applied to dev and prod; only tfvars differ.
###############################################################################

# One customer-managed key per environment for data at rest
data "aws_iam_policy_document" "kms_platform" {
  #checkov:skip=CKV_AWS_111:KMS key policy - "*" resource means this key only
  #checkov:skip=CKV_AWS_356:KMS key policy - "*" resource means this key only
  #checkov:skip=CKV_AWS_109:KMS key policy - account root delegation to IAM is the AWS default pattern
  statement {
    sid       = "AccountAdministration"
    actions   = ["kms:*"]
    resources = ["*"] # in a key policy "*" means "this key"
    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }

  # CloudWatch Logs encrypts the WAF log group with this key
  statement {
    sid = "CloudWatchLogs"
    actions = [
      "kms:Encrypt*",
      "kms:Decrypt*",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = ["*"]
    principals {
      type        = "Service"
      identifiers = ["logs.${var.region}.amazonaws.com"]
    }
    condition {
      test     = "ArnLike"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values   = ["arn:${data.aws_partition.current.partition}:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:*"]
    }
  }
}

resource "aws_kms_key" "platform" {
  description             = "${local.name} data encryption (RDS, S3, Secrets, Logs)"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms_platform.json
}

resource "aws_kms_alias" "platform" {
  name          = "alias/${local.name}"
  target_key_id = aws_kms_key.platform.key_id
}

module "vpc" {
  source = "../../modules/vpc"

  name               = local.name
  cidr               = var.vpc_cidr
  az_count           = var.az_count
  single_nat_gateway = var.single_nat_gateway
  tags               = local.tags
}

module "eks" {
  source = "../../modules/eks"

  name                         = local.name
  kubernetes_version           = var.kubernetes_version
  vpc_id                       = module.vpc.vpc_id
  private_subnet_ids           = module.vpc.private_subnet_ids
  endpoint_public_access       = var.eks_endpoint_public_access
  endpoint_public_access_cidrs = var.eks_endpoint_public_access_cidrs
  admin_role_arns              = var.eks_admin_role_arns
  deployer_role_arns           = [aws_iam_role.github_deploy.arn]
  node_groups                  = var.node_groups
  deletion_protection          = var.deletion_protection
  tags                         = local.tags
}

module "rds" {
  source = "../../modules/rds"

  name                       = local.name
  vpc_id                     = module.vpc.vpc_id
  db_subnet_group_name       = module.vpc.database_subnet_group_name
  allowed_security_group_ids = [module.eks.node_security_group_id]
  kms_key_arn                = aws_kms_key.platform.arn
  instance_class             = var.db_instance_class
  multi_az                   = var.db_multi_az
  backup_retention_days      = var.db_backup_retention_days
  deletion_protection        = var.deletion_protection
  tags                       = local.tags
}

module "observability" {
  source = "../../modules/observability"

  name               = local.name
  cluster_name       = module.eks.cluster_name
  kms_key_arn        = aws_kms_key.platform.arn
  log_retention_days = var.log_retention_days
  force_destroy      = !var.deletion_protection
  tags               = local.tags
}
