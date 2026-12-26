# Role for the ui-infra and ui-deploy workflows (docs/ui-implementation.md).

locals {
  ui_prefix = "ui-test"
}

resource "aws_iam_role" "ui_test" {
  # same trust policy as the SQS role: this repo, master branch only
  name                 = "gha-${local.ui_prefix}"
  assume_role_policy   = data.aws_iam_policy_document.github_trust.json
  max_session_duration = 3600

}

data "aws_iam_policy_document" "ui_test" {
  statement {
    sid       = "TfStateList"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.tfstate.arn]

  }
  statement {
    sid       = "TfStateObjects"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.tfstate.arn}/${local.ui_prefix}/*"]
  }
  # --- Bucket that holds the UI releases ---
  statement {
    sid     = "UiBucket"
    actions = ["s3:*"]
    resources = [
      "arn:aws:s3:::${local.ui_prefix}-*",
      "arn:aws:s3:::${local.ui_prefix}-*/*",
    ]
  }

  # --- CloudFront: distribution ids are random, so names cannot limit this ---
  statement {
    sid       = "CloudFront"
    actions   = ["cloudfront:*"]
    resources = ["*"]
  }

  # --- Reading and writing KV entries is a separate service ---
  statement {
    sid       = "KeyValueStoreData"
    actions   = ["cloudfront-keyvaluestore:*"]
    resources = ["arn:aws:cloudfront::${local.account_id}:key-value-store/*"]
  }
}

resource "aws_iam_role_policy" "ui_test" {
  name   = "terraform-${local.ui_prefix}"
  role   = aws_iam_role.ui_test.id
  policy = data.aws_iam_policy_document.ui_test.json
}

