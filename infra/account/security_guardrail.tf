# Security guardrail, the "if" half (an EventBridge rule). Account-wide on
# purpose: a security group change doesn't belong to dev or prod, so one
# guard watches them all. Per-environment alerts live in envs/<env>/eventbridge.tf.
#
# IF   CloudTrail records someone adding an inbound security group rule
# THEN run the guardrail Lambda (lambda.tf), which removes it if it opens
#      SSH/RDP to the internet.
#
# EventBridge rules are regional: this one watches eu-west-2 only.

resource "aws_cloudwatch_event_rule" "sg_opened" {
  name        = "${var.project}-sg-ingress-added"
  description = "Someone added an inbound rule to a security group."

  event_pattern = jsonencode({
    source        = ["aws.ec2"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource = ["ec2.amazonaws.com"]
      eventName   = ["AuthorizeSecurityGroupIngress"]
    }
  })
}

resource "aws_cloudwatch_event_target" "sg_opened_to_lambda" {
  rule = aws_cloudwatch_event_rule.sg_opened.name
  arn  = aws_lambda_function.sg_guardrail.arn
}
