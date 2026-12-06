aws_region = "eu-west-2"
project    = "retirewell"

# Learning account: one year. Regulated companies often keep audit logs for 7 years.
trail_log_retention_days = 365

# Only this repo's main branch may use the CI role (github_oidc.tf).
# GitHub's token names the repo with its owner and repo IDs (uzoebele/retirewell),
# so a deleted repo name re-registered by someone else can never match.
# Found in CloudTrail: AssumeRoleWithWebIdentity event, userIdentity.userName.
github_repo = "uzoebele@209199438/retirewell@1479557382"

# Slack security alerts. IDs are not secrets (useless without access to the workspace).
slack_workspace_id        = "T0CPGT50FDG"
slack_security_channel_id = "C0CPBBT4M9D" # #security-alerts
