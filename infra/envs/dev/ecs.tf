# ECS cluster: the "building" every service and task runs in.
# Task definitions (the recipes) are in ecs_task_definitions.tf,
# services (the managers that keep tasks running) in ecs_services.tf.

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
