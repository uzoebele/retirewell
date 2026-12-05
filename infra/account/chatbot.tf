# Security alerts to Slack, through AWS's chat connector ("Amazon Q Developer
# in chat applications", formerly AWS Chatbot). Same idea as
# envs/dev/chatbot.tf, but for the account-wide security topic, posting to
# its own channel so security alerts don't get lost among app alerts.
#
# The connector's API doesn't exist in eu-west-2, so this one resource lives
# in var.chatbot_region. The SNS topic stays in eu-west-2; that's allowed.

data "aws_iam_policy_document" "chatbot_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["chatbot.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "security_chatbot" {
  name               = "${var.project}-security-chatbot"
  assume_role_policy = data.aws_iam_policy_document.chatbot_assume.json
}

resource "aws_iam_role_policy_attachment" "security_chatbot_read_cloudwatch" {
  role       = aws_iam_role.security_chatbot.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
}

resource "aws_chatbot_slack_channel_configuration" "security_alerts" {
  region = var.chatbot_region

  configuration_name = "${var.project}-security-alerts"
  slack_team_id      = var.slack_workspace_id
  slack_channel_id   = var.slack_security_channel_id
  iam_role_arn       = aws_iam_role.security_chatbot.arn
  sns_topic_arns     = [aws_sns_topic.security_alerts.arn]
  logging_level      = "ERROR"

  # Guardrail: the most anyone in the channel can ever do through the bot.
  # Read-only CloudWatch, nothing else.
  guardrail_policy_arns = ["arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"]
}
