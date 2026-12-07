environment         = "prod"
region              = "ap-south-1"
allowed_account_ids = ["111111111111"] # replace (ideally a separate prod account)
github_org          = "your-github-user"
github_repo         = "devops-assessment"

vpc_cidr           = "10.20.0.0/16"
az_count           = 3
single_nat_gateway = false # NAT per AZ

kubernetes_version = "1.35"
# Restrict the public API to office/VPN egress IPs; CI deploys from
# self-hosted runners inside the VPC in a hardened setup.
eks_endpoint_public_access_cidrs = ["203.0.113.0/24"]
eks_admin_role_arns              = ["arn:aws:iam::111111111111:role/PlatformAdmin"]

node_groups = {
  general = {
    instance_types = ["m6i.large", "m6a.large"]
    capacity_type  = "ON_DEMAND"
    min_size       = 3
    max_size       = 9
    desired_size   = 3
    disk_size      = 80
  }
}

db_instance_class        = "db.r7g.large"
db_multi_az              = true
db_backup_retention_days = 14
deletion_protection      = true
log_retention_days       = 90
