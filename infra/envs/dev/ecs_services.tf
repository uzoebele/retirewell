# ECS services: the "managers". Each keeps desired_count tasks running from
# its task definition (ecs_task_definitions.tf) and replaces any that die.
# Tasks themselves are never written in Terraform; services create them.

# --- Backend services: private, reachable by name through Service Connect ----

resource "aws_ecs_service" "backend" {
  for_each = local.backend_services

  name            = each.key
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.svc[each.key].arn
  desired_count   = each.value.desired_count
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

  enable_execute_command = true # ECS Exec: shell into running tasks (uses SSM)

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200 # blue/green needs room for a full green copy
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  # Blue/green instead of rolling: start a full green copy, shift traffic in
  # one go, keep blue for the bake time so rollback is instant, then remove it.
  deployment_configuration {
    strategy             = "CANARY"
    bake_time_in_minutes = "8"

    canary_configuration {
      canary_percent              = 10
      canary_bake_time_in_minutes = "8"
    }
  }

  health_check_grace_period_seconds = 60

  network_configuration {
    subnets          = aws_subnet.app[*].id
    security_groups  = [aws_security_group.web.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.web.arn # blue
    container_name   = "web"
    container_port   = 8080

    advanced_configuration {
      alternate_target_group_arn = aws_lb_target_group.web_green.arn
      production_listener_rule   = aws_lb_listener_rule.web.arn
      test_listener_rule         = aws_lb_listener_rule.healthz_no_auth.arn
      role_arn                   = aws_iam_role.ecs_infrastructure_lb.arn
    }
  }

  # Client only: web calls the backends by name but nobody calls web this way.
  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.main.arn
  }

  # nginx looks up the backend names at startup, so they must exist first.
  # The listener rules and the role's permissions must exist before ECS uses them.
  depends_on = [
    aws_ecs_service.backend,
    aws_lb_listener_rule.web,
    aws_iam_role_policy_attachment.ecs_infrastructure_lb,
    aws_iam_role_policy.ecs_infrastructure_lb_cognito,
  ]

  # Auto scaling owns the task count now (autoscaling.tf), not Terraform.
  lifecycle {
    ignore_changes = [desired_count]
  }
}
