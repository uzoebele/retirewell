# Slack alerts through AWS's chat connector ("Amazon Q Developer in chat
# applications", formerly AWS Chatbot). Same SNS topic as the email alerts:
# Slack is just one more subscriber. No code, no webhook secret.
#
# One-time manual step (cannot be done in Terraform): authorise the Slack
# workspace in the AWS console. That gives the workspace ID used below.
#
# The connector's API doesn't exist in eu-west-2, so this one resource lives
# in var.chatbot_region. The SNS topic stays in eu-west-2; that's allowed.

# The role the connector uses. It only needs to read alarm details/graphs.
data "aws_iam_policy_document" "chatbot_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["chatbot.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "chatbot" {
  name               = "${local.name}-chatbot"
  assume_role_policy = data.aws_iam_policy_document.chatbot_assume.json
}

resource "aws_iam_role_policy_attachment" "chatbot_read_cloudwatch" {
  role       = aws_iam_role.chatbot.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
}

resource "aws_chatbot_slack_channel_configuration" "alerts" {
  region = var.chatbot_region

  configuration_name = "${local.name}-alerts"
  slack_team_id      = var.slack_workspace_id
  slack_channel_id   = var.slack_channel_id
  iam_role_arn       = aws_iam_role.chatbot.arn
  sns_topic_arns     = [aws_sns_topic.alerts.arn]
  logging_level      = "ERROR"

  # Guardrail: the most anyone in the channel can ever do through the bot,
  # whatever the role allows. Read-only CloudWatch, nothing else.
  guardrail_policy_arns = ["arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"]
}
