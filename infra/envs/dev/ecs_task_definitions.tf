# Task definitions: the "recipe" for each container (image, CPU, memory,
# port, roles, health check, logs). One per service, from local.services.
# ECS stores these as JSON; jsonencode() below writes that JSON for us.

resource "aws_ecs_task_definition" "svc" {
  for_each = local.services

  family                   = "${local.name}-${each.key}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc" # each task gets its own IP + security group
  cpu                      = each.value.cpu
  memory                   = each.value.memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name      = each.key
    image     = "${data.aws_ecr_repository.svc[each.key].repository_url}:${var.image_tag}"
    essential = true

    portMappings = [{
      name          = "http" # Service Connect refers to the port by this name
      containerPort = each.value.port
      protocol      = "tcp"
      appProtocol   = "http"
    }]

    environment = [for k, v in each.value.env : { name = k, value = v }]

    # Injected at task start from Secrets Manager; never stored in the image.
    secrets = each.value.db ? [{
      name      = "PGPASSWORD"
      valueFrom = "${aws_db_instance.main.master_user_secret[0].secret_arn}:password::"
    }] : []

    # ECS ignores the Dockerfile HEALTHCHECK, so it is defined here.
    healthCheck = {
      command     = each.value.health
      interval    = 15
      timeout     = 5
      retries     = 3
      startPeriod = 30
    }

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.svc[each.key].name
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "ecs"
      }
    }
  }])
}
