variable "aws_region" {
  description = "AWS region for the S3 bucket"
  type        = string
  default     = "ap-southeast-1"
}

variable "name_prefix" {
  description = "Prefix of every resource name; the CI role depends on it"
  type        = string
  default     = "ui-test"
}

variable "api_domain" {
  description = "DNS name of the API load balancer; empty = no API"
  type        = string
  default     = ""
}
