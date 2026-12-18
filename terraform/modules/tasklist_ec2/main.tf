variable "environment" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "config" {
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

locals {
  name = "tasklist-${var.environment}"
}

module "network" {
  source   = "../network"
  name     = local.name
  vpc_cidr = var.vpc_cidr
}

module "minikube" {
  source               = "../minikube"
  name                 = local.name
  vpc_id               = module.network.vpc_id
  subnet_id            = module.network.public_subnet_id
  operator_cidr        = var.config.operator_cidr
  ssh_public_key       = var.config.ssh_public_key
  app_version          = var.config.app_version
  chart_ref            = var.config.chart_ref
  instance_type        = var.config.instance_type
  iam_instance_profile = var.config.iam_instance_profile
  node_port            = var.config.node_port
}

output "public_ip" {
  value = module.minikube.public_ip
}

output "application_url" {
  value = "http://${module.minikube.public_ip}:${var.config.node_port}"
}
