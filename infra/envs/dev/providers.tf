# Which Terraform and AWS provider versions this code needs, and how the
# AWS provider is configured for the dev environment.
terraform {
  required_version = ">= 1.10" # 1.10+ for S3 native state locking

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0" # any 6.x, never a surprise jump to 7.0
    }
    random = {
      source  = "hashicorp/random" # generates the Redis password
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = var.aws_region

  # Added to every resource automatically: what it belongs to and how it's managed.
  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}
