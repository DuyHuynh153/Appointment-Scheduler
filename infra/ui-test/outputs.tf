output "url" {
  description = "Address of the UI"
  value       = "https://${aws_cloudfront_distribution.ui.domain_name}"
}

output "bucket" {
  description = "Bucket that holds the releases"
  value       = aws_s3_bucket.ui.id
}

output "kvs_arn" {
  description = "Key-value store that holds the active version"
  value       = aws_cloudfront_key_value_store.ui.arn
}
