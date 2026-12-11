# Two roles for ECS tasks, a classic interview question:
#
#   execution role  used by ECS itself to START the task: pull the image,
#                   write logs, fetch secrets.
#   task role       used by YOUR CODE while it runs. Our services call no AWS
#                   APIs, so it gets no permissions at all (least privilege).

data "aws_iam_policy_document" "ecs_tasks_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "${local.name}-ecs-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

# AWS-managed policy: pull from ECR + write to CloudWatch Logs.
resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Read the database secret, and only that secret.
resource "aws_iam_role_policy" "execution_db_secret" {
  name = "read-db-secret"
  role = aws_iam_role.execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = aws_db_instance.main.master_user_secret[0].secret_arn
    }]
  })
}

resource "aws_iam_role" "task" {
  name               = "${local.name}-ecs-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

# ECS Exec: the SSM agent inside the container opens the shell tunnel.
# It runs inside the task, so the permission goes on the TASK role.
resource "aws_iam_role_policy" "task_ecs_exec" {
  name = "ecs-exec"
  role = aws_iam_role.task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ssmmessages:CreateControlChannel",
        "ssmmessages:CreateDataChannel",
        "ssmmessages:OpenControlChannel",
        "ssmmessages:OpenDataChannel",
      ]
      Resource = "*"
    }]
  })
}

# A third role, for blue/green: used by the ECS service itself (not a task)
# to edit the load balancer's listener rules when it flips blue -> green.
data "aws_iam_policy_document" "ecs_service_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ecs_infrastructure_lb" {
  name               = "${local.name}-ecs-infra-lb"
  assume_role_policy = data.aws_iam_policy_document.ecs_service_assume.json
}

resource "aws_iam_role_policy_attachment" "ecs_infrastructure_lb" {
  role       = aws_iam_role.ecs_infrastructure_lb.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonECSInfrastructureRolePolicyForLoadBalancers"
}

# Our production rule has a Cognito login step. To edit a rule like that, AWS
# checks the editor can read the Cognito app client; the managed policy above
# doesn't include it (the first blue/green deploy failed with AccessDenied).
resource "aws_iam_role_policy" "ecs_infrastructure_lb_cognito" {
  name = "read-cognito-client"
  role = aws_iam_role.ecs_infrastructure_lb.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "cognito-idp:DescribeUserPoolClient"
      Resource = aws_cognito_user_pool.main.arn
    }]
  })
}
