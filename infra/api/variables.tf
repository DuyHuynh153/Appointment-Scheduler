variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "ap-southeast-1"
}

variable "name_prefix" {
  description = "Prefix of every resource name; the CI role depends on it"
  type        = string
  default     = "api-dev"
}

variable "vpc_cidr" {
  description = "Private address range of the VPC"
  type        = string
  default     = "10.0.0.0/16"
}
