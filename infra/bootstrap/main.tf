# Bootstrap: creates the S3 bucket that stores Terraform state for all other
# infrastructure.
#
# Chicken and egg: this config can't keep its state in a bucket that doesn't
# exist yet, so it uses LOCAL state (terraform.tfstate in this folder, which
# .gitignore keeps out of Git). Run it once; everything else uses the bucket.

terraform {
  required_version = ">= 1.10" # 1.10+ is needed for S3 native state locking

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0" # any 6.x release, never a surprise jump to 7.0
    }
  }
}

provider "aws" {
  region = "eu-west-2" # pinned in code, never taken from someone's laptop

  # Every resource gets these tags automatically: who owns it, how it's managed.
  default_tags {
    tags = {
      Project   = "retirewell"
      ManagedBy = "terraform"
    }
  }
}

# Looks up the account we're logged into, so the account ID isn't hardcoded
# in a public repo.
data "aws_caller_identity" "current" {}

# The bucket itself. Bucket names are global across ALL of AWS, so we add the
# account ID to make ours unique.
resource "aws_s3_bucket" "state" {
  bucket = "retirewell-tfstate-${data.aws_caller_identity.current.account_id}"

  # Safety net: terraform destroy refuses to delete this bucket.
  lifecycle {
    prevent_destroy = true
  }
}

# Versioning: every save of the state keeps the previous copy -> recover a bad state.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Encryption at rest: the state holds secrets in plain text.
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Block every form of public access, even if someone misconfigures it later.
resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Encryption in transit: refuse any request that isn't HTTPS.
resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })

  depends_on = [aws_s3_bucket_public_access_block.state]
}

output "state_bucket" {
  description = "Name of the state bucket; the main infrastructure points its backend here."
  value       = aws_s3_bucket.state.bucket
}
