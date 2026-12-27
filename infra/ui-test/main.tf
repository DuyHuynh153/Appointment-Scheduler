data "aws_caller_identity" "current" {}

# ---------------------------------------------------------------
# S3: every UI release, under /releases/<version>/
# ---------------------------------------------------------------

resource "aws_s3_bucket" "ui" {
  # Bucket names are globally unique, so add the account id.
  bucket        = "${var.name_prefix}-${data.aws_caller_identity.current.account_id}"
  force_destroy = true # test bucket: destroy even when it holds releases
}

resource "aws_s3_bucket_public_access_block" "ui" {
  bucket = aws_s3_bucket.ui.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Only our distribution can read the bucket.
data "aws_iam_policy_document" "ui_bucket" {
  statement {
    # ListBucket makes S3 answer 404 instead of 403 for a missing file.
    actions   = ["s3:GetObject", "s3:ListBucket"]
    resources = [aws_s3_bucket.ui.arn, "${aws_s3_bucket.ui.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.ui.arn]
    }
  }
}


resource "aws_s3_bucket_policy" "ui" {
  bucket = aws_s3_bucket.ui.id
  policy = data.aws_iam_policy_document.ui_bucket.json
}

# ---------------------------------------------------------------
# KV and the function that reads it
# ---------------------------------------------------------------

# The "active" key is written by ui-deploy.yml, never by Terraform, so
# "apply" cannot undo a version switch.
resource "aws_cloudfront_key_value_store" "ui" {
  name    = "${var.name_prefix}-versions"
  comment = "Key active = UI version being served"
}

resource "aws_cloudfront_function" "router" {
  name    = "${var.name_prefix}-router"
  runtime = "cloudfront-js-2.0" # key-value stores need 2.0
  comment = "Serve index.html of the active UI version"
  publish = true
  code    = file("${path.module}/router.js")

  key_value_store_associations = [aws_cloudfront_key_value_store.ui.arn]
}


# ---------------------------------------------------------------
# CloudFront
# ---------------------------------------------------------------

resource "aws_cloudfront_origin_access_control" "ui" {
  name                              = "${var.name_prefix}-s3"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_viewer" {
  name = "Managed-AllViewer"
}

resource "aws_cloudfront_distribution" "ui" {
  enabled = true
  comment = "Versioned UI test"

  origin {
    origin_id                = "releases"
    domain_name              = aws_s3_bucket.ui.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.ui.id
  }


  # The API stack is separate and often destroyed, so this origin is optional.
  dynamic "origin" {
    for_each = var.api_domain == "" ? [] : [var.api_domain]

    content {
      origin_id   = "api"
      domain_name = origin.value

      custom_origin_config {
        origin_protocol_policy = "http-only" # the load balancer has no certificate
        http_port              = 80
        https_port             = 443
        origin_ssl_protocols   = ["TLSv1.2"]
      }
    }
  }

  default_cache_behavior {
    target_origin_id       = "releases"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = data.aws_cloudfront_cache_policy.optimized.id
    compress               = true

    # Runs before the cache lookup, so each version is cached separately.
    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.router.arn
    }
  }


  # Checked before the default behavior, so the router function does not run.
  dynamic "ordered_cache_behavior" {
    for_each = var.api_domain == "" ? [] : [var.api_domain]

    content {
      path_pattern             = "/api/*"
      target_origin_id         = "api"
      viewer_protocol_policy   = "https-only"
      allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
      cached_methods           = ["GET", "HEAD"]
      cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
      origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer.id
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
