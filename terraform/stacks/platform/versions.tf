terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Partial configuration: bucket/key/region come from
  # environments/<env>/backend.hcl  ->  terraform init -backend-config=...
  backend "s3" {
    encrypt      = true
    use_lockfile = true # S3 native state locking (Terraform >= 1.10)
  }
}

provider "aws" {
  region = var.region

  # Guard rail: refuse to run against the wrong AWS account
  allowed_account_ids = var.allowed_account_ids

  default_tags {
    tags = local.tags
  }
}
