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
    key          = "tasklist/dev/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "eu-north-1"
  default_tags {
    tags = {
      Project     = "ONPK-TaskList"
      Environment = "dev"
      ManagedBy   = "Terraform"
    }
  }
}

variable "config" {
  description = "Operator access and application release configuration."
  type = object({
    operator_cidr        = string
    ssh_public_key       = string
    app_version          = optional(string, "1.0.4")
    chart_ref            = optional(string, "main")
    instance_type        = optional(string, "t3.medium")
    iam_instance_profile = optional(string)
    node_port            = optional(number, 30080)
  })
}

module "tasklist" {
  source      = "../../modules/tasklist_ec2"
  environment = "dev"
  vpc_cidr    = "10.30.0.0/16"
  config      = var.config
}

output "public_ip" {
  value = module.tasklist.public_ip
}

output "application_url" {
  value = module.tasklist.application_url
}
