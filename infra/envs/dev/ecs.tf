# ECS on Fargate: the cluster, one task definition per service, one service each.

resource "aws_ecs_cluster" "main" {
  name = local.name

  setting {
    name  = "containerInsights" # CPU/memory/network metrics in CloudWatch
    value = "enabled"
  }
}

# Service Connect namespace: services find each other by name
# (http://accounts:8000), the same names docker-compose used.
resource "aws_service_discovery_http_namespace" "main" {
  name = "${local.name}.local"
}

# Log groups for the containers live in cloudwatch.tf.

# --- Task definitions: the "recipe" for each container ------------------------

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
    image     = "${aws_ecr_repository.svc[each.key].repository_url}:${var.image_tag}"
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

# --- Backend services: private, reachable by name through Service Connect ----

resource "aws_ecs_service" "backend" {
  for_each = local.backend_services

  name            = each.key
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.svc[each.key].arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  # Rolling deploy: start new tasks before stopping old ones; if the new
  # version never becomes healthy, roll back automatically.
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = aws_subnet.app[*].id
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false
  }

  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.main.arn

    service {
      port_name      = "http"
      discovery_name = each.key

      client_alias {
        dns_name = each.key # other services call http://<name>:8000
        port     = 8000
      }
    }
  }
}

# --- web: the only service behind the load balancer --------------------------

resource "aws_ecs_service" "web" {
  name            = "web"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.svc["web"].arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  health_check_grace_period_seconds = 60

  network_configuration {
    subnets          = aws_subnet.app[*].id
    security_groups  = [aws_security_group.web.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.web.arn
    container_name   = "web"
    container_port   = 8080
  }

  # Client only: web calls the backends by name but nobody calls web this way.
  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.main.arn
  }

  # nginx looks up the backend names at startup, so they must exist first.
  depends_on = [aws_ecs_service.backend, aws_lb_listener.https]
}
