# Lambda: the "then" half. Custom code, because no built-in AWS feature
# removes a bad security group rule on its own. Code: lambda/sg_guardrail.py

locals {
  guardrail_name = "${var.project}-sg-guardrail"
}

# Terraform zips the Python file; the zip is a build artifact (git-ignored).
data "archive_file" "sg_guardrail" {
  type        = "zip"
  source_file = "${path.module}/lambda/sg_guardrail.py"
  output_path = "${path.module}/build/sg_guardrail.zip"
}

# --- Permissions: exactly what the code does, nothing more -------------------

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "sg_guardrail" {
  name               = local.guardrail_name
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

data "aws_iam_policy_document" "sg_guardrail" {
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.sg_guardrail.arn}:*"]
  }

  statement {
    sid       = "FixSecurityGroups"
    actions   = ["ec2:DescribeSecurityGroupRules", "ec2:RevokeSecurityGroupIngress"]
    resources = ["*"] # it must be able to fix any group in the account
  }

  statement {
    sid       = "Alert"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.security_alerts.arn]
  }
}

resource "aws_iam_role_policy" "sg_guardrail" {
  name   = "guardrail"
  role   = aws_iam_role.sg_guardrail.id
  policy = data.aws_iam_policy_document.sg_guardrail.json
}

# --- The function ---------------------------------------------------------------

# Created by us (not by Lambda) so it has a retention period.
resource "aws_cloudwatch_log_group" "sg_guardrail" {
  name              = "/aws/lambda/${local.guardrail_name}"
  retention_in_days = 30
}

resource "aws_lambda_function" "sg_guardrail" {
  function_name    = local.guardrail_name
  description      = "Removes security group rules that open SSH/RDP to the internet."
  role             = aws_iam_role.sg_guardrail.arn
  runtime          = "python3.13"
  architectures    = ["arm64"] # Graviton: cheaper per second
  handler          = "sg_guardrail.handler"
  filename         = data.archive_file.sg_guardrail.output_path
  source_code_hash = data.archive_file.sg_guardrail.output_base64sha256 # redeploy when the code changes
  timeout          = 30

  environment {
    variables = {
      ALERT_TOPIC_ARN = aws_sns_topic.security_alerts.arn
    }
  }

  depends_on = [aws_cloudwatch_log_group.sg_guardrail, aws_iam_role_policy.sg_guardrail]
}

# Allow our EventBridge rule (and only that rule) to run the function.
resource "aws_lambda_permission" "from_eventbridge" {
  statement_id  = "AllowEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.sg_guardrail.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.sg_opened.arn
}
