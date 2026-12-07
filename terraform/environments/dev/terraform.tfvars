environment         = "dev"
region              = "ap-south-1"
allowed_account_ids = ["111111111111"] # replace with your AWS account ID
github_org          = "your-github-user"
github_repo         = "devops-assessment"

vpc_cidr           = "10.10.0.0/16"
az_count           = 2
single_nat_gateway = true # cost saving, not AZ-resilient

kubernetes_version = "1.35"
node_groups = {
  general = {
    instance_types = ["t3.large", "t3a.large"]
    capacity_type  = "SPOT" # cheap, interruptions acceptable in dev
    min_size       = 2
    max_size       = 4
    desired_size   = 2
  }
}

db_instance_class        = "db.t4g.micro"
db_multi_az              = false
db_backup_retention_days = 1
deletion_protection      = false
log_retention_days       = 14
