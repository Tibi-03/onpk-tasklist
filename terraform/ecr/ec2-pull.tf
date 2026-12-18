data "aws_iam_policy_document" "ec2_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_pull" {
  name               = "onpk-tasklist-ec2-ecr-pull"
  assume_role_policy = data.aws_iam_policy_document.ec2_trust.json
}

data "aws_iam_policy_document" "ecr_pull" {
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
    ]
    resources = [for repository in aws_ecr_repository.tasklist : repository.arn]
  }
}

resource "aws_iam_role_policy" "ecr_pull" {
  name   = "pull-tasklist-images"
  role   = aws_iam_role.ec2_pull.id
  policy = data.aws_iam_policy_document.ecr_pull.json
}

resource "aws_iam_instance_profile" "ec2_pull" {
  name = aws_iam_role.ec2_pull.name
  role = aws_iam_role.ec2_pull.name
}

output "ec2_pull_instance_profile_name" {
  value = aws_iam_instance_profile.ec2_pull.name
}
