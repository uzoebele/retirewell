# FireLens lab: a one-off task with 2 containers (app + log-router sidecar).
# The app's logs go to the sidecar (Fluent Bit), which ships them to CloudWatch.
# Lab only: delete this file when done.

# Where the logs end up.
resource "aws_cloudwatch_log_group" "firelens_lab" {
  name              = "/ecs/${local.name}/firelens-lab"
  retention_in_days = 1
}

# The sidecar runs INSIDE the task, so it uses the TASK role to write logs.
resource "aws_iam_role" "firelens_lab" {
  name               = "${local.name}-firelens-lab"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

resource "aws_iam_role_policy" "firelens_lab" {
  name = "write-logs"
  role = aws_iam_role.firelens_lab.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
      Resource = "${aws_cloudwatch_log_group.firelens_lab.arn}:*"
    }]
  })
}

resource "aws_ecs_task_definition" "firelens_lab" {
  family                   = "${local.name}-firelens-lab"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.firelens_lab.arn

  container_definitions = jsonencode([
    # 1) The SIDECAR: Fluent Bit, the log router.
    {
      name                  = "log-router"
      image                 = "public.ecr.aws/aws-observability/aws-for-fluent-bit:stable"
      essential             = true
      firelensConfiguration = { type = "fluentbit" } # this line makes it FireLens

      # The router's OWN logs still use plain awslogs.
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.firelens_lab.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = "router"
        }
      }
    },

    # 2) The APP: says hello 10 times, then exits.
    {
      name      = "app"
      image     = "public.ecr.aws/docker/library/busybox:latest"
      essential = true
      command   = ["sh", "-c", "for i in 1 2 3 4 5 6 7 8 9 10; do echo hello from app $i; sleep 5; done"]

      # Start the router first, or the first logs are lost.
      dependsOn = [{ containerName = "log-router", condition = "START" }]

      # awsfirelens = "send my logs to the sidecar". Options = where it ships them.
      logConfiguration = {
        logDriver = "awsfirelens"
        options = {
          Name              = "cloudwatch_logs"
          region            = var.aws_region
          log_group_name    = aws_cloudwatch_log_group.firelens_lab.name
          log_stream_prefix = "firelens-"
          auto_create_group = "false"
        }
      }
    }
  ])
}
