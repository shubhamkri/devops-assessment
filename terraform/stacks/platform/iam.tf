###############################################################################
# Workload identities (EKS Pod Identity) - each controller gets its own
# least-privilege role, bound to exactly one namespace/service account.
###############################################################################

module "aws_lb_controller_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.12"

  name                            = "${local.name}-aws-lbc"
  attach_aws_lb_controller_policy = true

  associations = {
    lbc = {
      cluster_name    = module.eks.cluster_name
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
    }
  }

  tags = local.tags
}

# External Secrets Operator may read ONLY the secrets this environment owns
module "external_secrets_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.12"

  name                                  = "${local.name}-external-secrets"
  attach_external_secrets_policy        = true
  external_secrets_secrets_manager_arns = [module.rds.master_user_secret_arn, aws_secretsmanager_secret.alertmanager.arn]
  external_secrets_kms_key_arns         = [aws_kms_key.platform.arn]
  external_secrets_kms_decrypt_all_keys = false
  external_secrets_create_permission    = false

  associations = {
    eso = {
      cluster_name    = module.eks.cluster_name
      namespace       = "external-secrets"
      service_account = "external-secrets"
    }
  }

  tags = local.tags
}

# Alertmanager receiver config (Slack webhook / PagerDuty key).
# Terraform creates the container only; the value is set out-of-band
# (console / CLI) so it never lands in state or Git.
resource "aws_secretsmanager_secret" "alertmanager" {
  name                    = "${local.name}/alertmanager"
  description             = "Alertmanager notification credentials"
  kms_key_id              = aws_kms_key.platform.arn
  recovery_window_in_days = var.deletion_protection ? 30 : 0
}

###############################################################################
# GitHub Actions deploy role for this environment.
# Can only read its image and describe the cluster; inside Kubernetes it maps to the
# `app-deployers` group which has namespace-scoped RBAC.
###############################################################################

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_iam_policy_document" "github_deploy_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_org}/${var.github_repo}:environment:${var.environment}"]
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  name                 = "${local.name}-github-deploy"
  assume_role_policy   = data.aws_iam_policy_document.github_deploy_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "github_deploy" {
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"] # action does not support resource scoping
  }
  statement {
    sid = "ReadImagesAndSignatures" # cosign verify before deploy
    actions = [
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:DescribeImages",
    ]
    resources = ["arn:${data.aws_partition.current.partition}:ecr:${var.region}:${data.aws_caller_identity.current.account_id}:repository/${var.ecr_repository}"]
  }
  statement {
    sid       = "DescribeCluster"
    actions   = ["eks:DescribeCluster"]
    resources = ["arn:${data.aws_partition.current.partition}:eks:${var.region}:${data.aws_caller_identity.current.account_id}:cluster/${local.name}"]
  }
}

resource "aws_iam_role_policy" "github_deploy" {
  name   = "eks-describe"
  role   = aws_iam_role.github_deploy.id
  policy = data.aws_iam_policy_document.github_deploy.json
}
