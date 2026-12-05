output "trail_name" {
  value = aws_cloudtrail.main.name
}

output "github_ci_role_arn" {
  description = "Role the GitHub Actions workflow assumes (aws-actions/configure-aws-credentials role-to-assume)."
  value       = aws_iam_role.github_ci.arn
}

output "trail_bucket" {
  description = "S3 bucket holding the audit log files."
  value       = aws_s3_bucket.trail.id
}
