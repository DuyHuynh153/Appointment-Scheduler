terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }

  backend "s3" {
    key          = "api-dev/terraform.tfstate" # the CI role can only use this prefix
    region       = "ap-southeast-1"
    use_lockfile = true
    encrypt      = true

  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      project    = var.name_prefix
      managed_by = "terraform"
      stack      = "api"
    }
  }
}
