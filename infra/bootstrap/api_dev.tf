# Role for the api-infra and api-deploy workflows (docs/api-implementation.md).

locals {
  api_prefix = "api-dev"
}

resource "aws_iam_role" "api_dev" {
  # The name does not start with "api-dev-", so the role cannot edit itself.
  name                 = "gha-${local.api_prefix}"
  assume_role_policy   = data.aws_iam_policy_document.github_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "api_dev" {
  name   = "terraform-${local.api_prefix}"
  role   = aws_iam_role.api_dev.id
  policy = data.aws_iam_policy_document.api_dev.json
}


data "aws_iam_policy_document" "api_dev" {
  # --- Terraform state ---
  statement {
    sid       = "TfStateList"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.tfstate.arn]
  }

  statement {
    sid       = "TfStateObjects"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.tfstate.arn}/${local.api_prefix}/*"]
  }

  # --- Network: VPC ids are random, so names cannot limit this ---
  # --- Network: VPC ids are random, so names cannot limit this ---
  statement {
    sid = "Network"
    actions = [
      "ec2:Describe*",
      "ec2:GetManagedPrefixListEntries",
      "ec2:CreateTags",
      "ec2:DeleteTags",
      "ec2:*Vpc",
      "ec2:ModifyVpcAttribute",
      "ec2:*Subnet",
      "ec2:ModifySubnetAttribute",
      "ec2:*InternetGateway",
      "ec2:*Route",
      "ec2:*RouteTable",
      "ec2:ReplaceRouteTableAssociation",
      "ec2:*SecurityGroup*",
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [local.region]
    }
  }

  # --- Services whose resources can be limited by name ---
  statement {
    sid = "NamedResources"
    actions = [
      "rds:*",
      "secretsmanager:*",
      "elasticloadbalancing:*",
      "ecs:*",
      "logs:*",
    ]
    resources = [
      "arn:aws:rds:${local.region}:${local.account_id}:*:${local.api_prefix}-*",
      # Creating a database also checks the default parameter and option groups.
      "arn:aws:rds:${local.region}:${local.account_id}:pg:default.*",
      "arn:aws:rds:${local.region}:${local.account_id}:og:default:*",
      "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:${local.api_prefix}-*",
      "arn:aws:elasticloadbalancing:${local.region}:${local.account_id}:*/${local.api_prefix}-*",
      "arn:aws:elasticloadbalancing:${local.region}:${local.account_id}:*/app/${local.api_prefix}-*",
      "arn:aws:ecs:${local.region}:${local.account_id}:*/${local.api_prefix}-*",
      "arn:aws:logs:${local.region}:${local.account_id}:log-group:/ecs/${local.api_prefix}-*",
    ]
  }

  # --- Actions that AWS does not limit by name, or that list everything ---
  statement {
    sid = "ReadAndRegister"
    actions = [
      "rds:Describe*",
      "rds:ListTagsForResource",
      "elasticloadbalancing:Describe*",
      "logs:DescribeLogGroups",
      "ecs:Describe*",
      "ecs:List*",
      "ecs:RegisterTaskDefinition",
      "ecs:DeregisterTaskDefinition",
    ]
    resources = ["*"]
  }

  # --- IAM roles used by the ECS tasks ---
  statement {
    sid = "TaskRoles"
    actions = [
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:GetRole",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:UpdateAssumeRolePolicy",
      "iam:PutRolePolicy",
      "iam:GetRolePolicy",
      "iam:DeleteRolePolicy",
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:ListInstanceProfilesForRole",
    ]
    resources = ["arn:aws:iam::${local.account_id}:role/${local.api_prefix}-*"]
  }

  statement {
    sid       = "PassRoleToEcs"
    actions   = ["iam:PassRole"]
    resources = ["arn:aws:iam::${local.account_id}:role/${local.api_prefix}-*"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }

  # --- Roles that AWS creates on first use of a service in an account ---
  statement {
    sid       = "ServiceLinkedRoles"
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["arn:aws:iam::${local.account_id}:role/aws-service-role/*"]

    condition {
      test     = "StringEquals"
      variable = "iam:AWSServiceName"
      values = [
        "ecs.amazonaws.com",
        "elasticloadbalancing.amazonaws.com",
        "rds.amazonaws.com",
      ]
    }
  }


}

