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

variable "github_repo" {
  description = "GitHub repo allowed to use the CI role, exactly as GitHub's OIDC token names it: owner@ownerId/name@repoId."
  type        = string
}

variable "slack_workspace_id" {
  description = "Slack workspace (team) ID authorised in the AWS chat connector console, starts with T."
  type        = string
}

variable "slack_security_channel_id" {
  description = "Slack channel ID for security alerts, starts with C. In Slack: channel name > About > bottom of the panel."
  type        = string
}

variable "chatbot_region" {
  description = "Region for the Slack connector config. Its API isn't available in every region (not eu-west-2)."
  type        = string
  default     = "us-east-2"
}

variable "trail_log_retention_days" {
  description = "Days to keep CloudTrail log files in S3 before deleting them."
  type        = number
}
