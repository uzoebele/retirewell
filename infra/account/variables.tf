variable "aws_region" {
  description = "Home region. The trail itself records every region."
  type        = string
}

variable "project" {
  description = "Project name, used in resource names and tags."
  type        = string
}

variable "alert_email" {
  description = "Email for security alerts. Leave empty for none. Set via TF_VAR_alert_email, not tfvars (the repo is public)."
  type        = string
  default     = ""
}

variable "trail_log_retention_days" {
  description = "Days to keep CloudTrail log files in S3 before deleting them."
  type        = number
}
