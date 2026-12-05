aws_region = "eu-west-2"
project    = "retirewell"

# Learning account: one year. Regulated companies often keep audit logs for 7 years.
trail_log_retention_days = 365

# Slack security alerts. IDs are not secrets (useless without access to the workspace).
slack_workspace_id = "T0CPGT50FDG"
