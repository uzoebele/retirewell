# EventBridge: "if this happens, then do that".
#
# IF   an ECS task in this cluster stops unexpectedly (crash or failed start)
# THEN send the stop reason to the alerts SNS topic (see cloudwatch.tf).
#
# No Lambda needed: EventBridge can reshape the message itself and send it
# straight to SNS. Normal stops during deploys/scale-in are ignored.

resource "aws_cloudwatch_event_rule" "task_stopped" {
  name        = "${local.name}-task-stopped"
  description = "A task in ${local.name} crashed or failed to start."

  event_pattern = jsonencode({
    source        = ["aws.ecs"]
    "detail-type" = ["ECS Task State Change"]
    detail = {
      clusterArn = [aws_ecs_cluster.main.arn]
      lastStatus = ["STOPPED"]
      # Only the bad reasons. A deploy replacing old tasks uses a different
      # stop code (ServiceSchedulerInitiated), so it doesn't alert anyone.
      stopCode = ["EssentialContainerExited", "TaskFailedToStart"]
    }
  })
}

resource "aws_cloudwatch_event_target" "task_stopped_to_sns" {
  rule = aws_cloudwatch_event_rule.task_stopped.name
  arn  = aws_sns_topic.alerts.arn

  # Pull the useful fields out of the event and build a readable message.
  #
  # The message MUST use Chatbot's "custom notification" JSON shape.
  # A plain text string reaches SNS fine but Chatbot silently drops it,
  # so it never shows up in Slack (we found 94 lost alerts this way).
  input_transformer {
    input_paths = {
      service = "$.detail.group" # e.g. "service:accounts"
      code    = "$.detail.stopCode"
      reason  = "$.detail.stoppedReason"
      task    = "$.detail.taskArn"
    }
    input_template = <<-EOT
      {
        "version": "1.0",
        "source": "custom",
        "content": {
          "textType": "client-markdown",
          "title": ":rotating_light: ECS task stopped unexpectedly",
          "description": "*Service:* <service>\n*Code:* <code>\n*Reason:* <reason>\n*Task:* <task>"
        }
      }
    EOT
  }
}
