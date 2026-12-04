# Where security alerts for the whole account go.

resource "aws_sns_topic" "security_alerts" {
  name = "${var.project}-security-alerts"
}

# Email subscription, only if an address is given. The repo is public, so set
# it in your shell, not in terraform.tfvars:
#   $env:TF_VAR_alert_email = "you@example.com"
resource "aws_sns_topic_subscription" "security_email" {
  count     = var.alert_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.security_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}
