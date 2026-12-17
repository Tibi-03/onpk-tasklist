data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name                = "onpk-tasklist-eks"
  controller_version  = "3.6.3"
  controller_sa       = "aws-load-balancer-controller"
  controller_oidc_url = trimprefix(module.eks.cluster_oidc_issuer_url, "https://")
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.8.0"

  name            = local.name
  cidr            = "10.50.0.0/16"
  azs             = slice(data.aws_availability_zones.available.names, 0, 2)
  public_subnets  = ["10.50.1.0/24", "10.50.2.0/24"]
  private_subnets = ["10.50.101.0/24", "10.50.102.0/24"]

  enable_nat_gateway = true
  single_nat_gateway = true

  public_subnet_tags  = { "kubernetes.io/role/elb" = "1" }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = "1" }
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.24.2"

  name               = local.name
  kubernetes_version = "1.36"
  upgrade_policy     = { support_type = "STANDARD" }

  endpoint_private_access                  = true
  endpoint_public_access                   = true
  endpoint_public_access_cidrs             = [var.operator_cidr]
  enable_cluster_creator_admin_permissions = true
  enable_irsa                              = true

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  addons = {
    vpc-cni = {
      before_compute = true
    }
    coredns    = {}
    kube-proxy = {}
  }

  eks_managed_node_groups = {
    tasklist = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = ["t3.medium"]
      min_size       = 1
      max_size       = 2
      desired_size   = 1
    }
  }

  depends_on = [module.vpc]
}

data "http" "controller_policy" {
  url = "https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v${local.controller_version}/docs/install/iam_policy.json"
}

data "aws_iam_policy_document" "controller_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [module.eks.oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.controller_oidc_url}:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.controller_oidc_url}:sub"
      values   = ["system:serviceaccount:kube-system:${local.controller_sa}"]
    }
  }
}

resource "aws_iam_role" "controller" {
  name               = "${local.name}-alb"
  assume_role_policy = data.aws_iam_policy_document.controller_trust.json
}

resource "aws_iam_role_policy" "controller" {
  name   = "aws-load-balancer-controller"
  role   = aws_iam_role.controller.id
  policy = data.http.controller_policy.response_body
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "controller_role_arn" {
  value = aws_iam_role.controller.arn
}

output "controller_version" {
  value = local.controller_version
}

output "controller_service_account" {
  value = local.controller_sa
}

output "operator_cidr" {
  value = var.operator_cidr
}
