terraform {
  required_version = ">= 1.10, < 2.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    region       = "eu-north-1"
    key          = "tasklist/ecr/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "eu-north-1"
  default_tags {
    tags = {
      Project     = "ONPK-TaskList"
      Environment = "shared"
      ManagedBy   = "Terraform"
    }
  }
}

variable "existing_github_oidc_provider_arn" {
  type        = string
  default     = null
  description = "Existing GitHub Actions IAM OIDC provider ARN, if already registered in this account."
}
