resource "aws_ecr_repository" "tasklist" {
  for_each             = toset(["frontend", "backend"])
  name                 = "onpk-tasklist-${each.key}"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true
}

resource "aws_iam_openid_connect_provider" "github" {
  count          = var.existing_github_oidc_provider_arn == null ? 1 : 0
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type = "Federated"
      identifiers = [
        coalesce(var.existing_github_oidc_provider_arn, one(aws_iam_openid_connect_provider.github[*].arn))
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:Tibi-03@101042817/onpk-tasklist@1466679612:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "github_ecr" {
  name               = "onpk-tasklist-github-ecr"
  assume_role_policy = data.aws_iam_policy_document.github_trust.json
}

data "aws_iam_policy_document" "ecr_publish" {
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [for repository in aws_ecr_repository.tasklist : repository.arn]
  }
}

resource "aws_iam_role_policy" "ecr_publish" {
  name   = "publish-tasklist-images"
  role   = aws_iam_role.github_ecr.id
  policy = data.aws_iam_policy_document.ecr_publish.json
}

output "github_ecr_role_arn" {
  value = aws_iam_role.github_ecr.arn
}

output "ecr_repositories" {
  value = { for component, repository in aws_ecr_repository.tasklist : component => repository.repository_url }
}
