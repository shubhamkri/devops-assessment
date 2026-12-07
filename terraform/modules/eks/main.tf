###############################################################################
# EKS cluster
#   * worker nodes in private subnets only
#   * Kubernetes secrets envelope-encrypted with a customer-managed KMS key
#   * control-plane audit/authenticator logs shipped to CloudWatch
#   * access managed with EKS Access Entries (no aws-auth ConfigMap)
#   * EKS Pod Identity for workload -> AWS IAM
###############################################################################

data "aws_partition" "current" {}

locals {
  admin_access_entries = {
    for i, arn in var.admin_role_arns : "admin-${i}" => {
      principal_arn = arn
      policy_associations = {
        admin = {
          policy_arn   = "arn:${data.aws_partition.current.partition}:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = { type = "cluster" }
        }
      }
    }
  }

  # CI deployer is mapped to a Kubernetes group; what that group may do is
  # defined with namespace-scoped RBAC (platform/rbac), not cluster-admin.
  deployer_access_entries = {
    for i, arn in var.deployer_role_arns : "deployer-${i}" => {
      principal_arn     = arn
      kubernetes_groups = ["app-deployers"]
    }
  }
}

module "ebs_csi_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.12"

  name                      = "${var.name}-ebs-csi"
  attach_aws_ebs_csi_policy = true
  tags                      = var.tags
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.30"

  name               = var.name
  kubernetes_version = var.kubernetes_version

  vpc_id                   = var.vpc_id
  subnet_ids               = var.private_subnet_ids
  control_plane_subnet_ids = var.private_subnet_ids

  endpoint_private_access      = true
  endpoint_public_access       = var.endpoint_public_access
  endpoint_public_access_cidrs = var.endpoint_public_access_cidrs

  authentication_mode                      = "API"
  enable_cluster_creator_admin_permissions = false
  access_entries                           = merge(local.admin_access_entries, local.deployer_access_entries)

  # Envelope encryption of Kubernetes Secrets (module creates a CMK with rotation)
  encryption_config = {
    resources = ["secrets"]
  }

  enabled_log_types                      = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
  cloudwatch_log_group_retention_in_days = var.log_retention_days

  # Pod Identity is used instead of IRSA, so no OIDC provider is needed.
  enable_irsa = false

  deletion_protection = var.deletion_protection

  addons = {
    vpc-cni = {
      before_compute = true
      configuration_values = jsonencode({
        enableNetworkPolicy = "true" # enforce Kubernetes NetworkPolicies
      })
    }
    eks-pod-identity-agent = {
      before_compute = true
    }
    coredns        = {}
    kube-proxy     = {}
    metrics-server = {}
    aws-ebs-csi-driver = {
      pod_identity_association = [{
        role_arn        = module.ebs_csi_pod_identity.iam_role_arn
        service_account = "ebs-csi-controller-sa"
      }]
    }
  }

  eks_managed_node_groups = {
    for name, ng in var.node_groups : name => {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = ng.instance_types
      capacity_type  = ng.capacity_type
      min_size       = ng.min_size
      max_size       = ng.max_size
      desired_size   = ng.desired_size
      labels         = merge({ "node-group" = name }, ng.labels)

      update_config = {
        max_unavailable_percentage = 33
      }

      # IMDSv2 only, hop limit 1: pods cannot steal the node's IAM credentials
      metadata_options = {
        http_endpoint               = "enabled"
        http_tokens                 = "required"
        http_put_response_hop_limit = 1
      }

      block_device_mappings = {
        xvda = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = ng.disk_size
            volume_type           = "gp3"
            encrypted             = true
            delete_on_termination = true
          }
        }
      }

      iam_role_additional_policies = {
        ssm = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
      }
    }
  }

  tags = var.tags
}
