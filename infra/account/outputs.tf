output "trail_name" {
  value = aws_cloudtrail.main.name
}

output "trail_bucket" {
  description = "S3 bucket holding the audit log files."
  value       = aws_s3_bucket.trail.id
}
