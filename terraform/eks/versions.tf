terraform {
  required_version = ">= 1.10, < 2.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.0"
    }
  }

  backend "s3" {
    region       = "eu-north-1"
    key          = "tasklist/eks/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "eu-north-1"
  default_tags {
    tags = {
      Project     = "ONPK-TaskList"
      Environment = "eks-demo"
      ManagedBy   = "Terraform"
    }
  }
}

variable "operator_cidr" {
  type        = string
  description = "Public IPv4 /32 used to reach the cluster API and frontend."

  validation {
    condition     = can(cidrnetmask(var.operator_cidr)) && endswith(var.operator_cidr, "/32") && var.operator_cidr != "0.0.0.0/32"
    error_message = "Use one operator IPv4 address with a /32 prefix."
  }
}

variable "existing_github_oidc_provider_arn" {
  type        = string
  default     = null
  description = "Existing GitHub Actions IAM OIDC provider ARN, if already registered in this account."
}
