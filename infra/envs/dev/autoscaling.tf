# Auto scaling for web: AWS adds or removes web tasks to keep CPU near the target.

# Thing 2 - the hiring limits: never fewer than 1 cook, never more than 3.
resource "aws_appautoscaling_target" "web" {
  service_namespace  = "ecs"
  resource_id        = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.web.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  min_capacity       = 1
  max_capacity       = 3
}

# Thing 3 - the thermostat: keep average CPU across web tasks near 50%.
resource "aws_appautoscaling_policy" "web_cpu" {
  name               = "${local.name}-web-cpu"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.web.service_namespace
  resource_id        = aws_appautoscaling_target.web.resource_id
  scalable_dimension = aws_appautoscaling_target.web.scalable_dimension

  target_tracking_scaling_policy_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
    target_value       = 50  # aim for 50% CPU
    scale_out_cooldown = 60  # hire fast
    scale_in_cooldown  = 300 # fire slow
  }
}
# Night: web off (saves money while nobody works)
resource "aws_appautoscaling_scheduled_action" "web_night" {
  name               = "${local.name}-web-night"
  service_namespace  = aws_appautoscaling_target.web.service_namespace
  resource_id        = aws_appautoscaling_target.web.resource_id
  scalable_dimension = aws_appautoscaling_target.web.scalable_dimension
  schedule           = "cron(0 19 ? * MON-FRI *)"
  timezone           = "America/New_York"

  scalable_target_action {
    min_capacity = 0
    max_capacity = 0
  }
}
# Morning: web back on (saves money while nobody works)
resource "aws_appautoscaling_scheduled_action" "web_morning" {
  name               = "${local.name}-web-morning"
  service_namespace  = aws_appautoscaling_target.web.service_namespace
  resource_id        = aws_appautoscaling_target.web.resource_id
  scalable_dimension = aws_appautoscaling_target.web.scalable_dimension
  schedule           = "cron(0 08 ? * MON-FRI *)"
  timezone           = "America/New_York"

  scalable_target_action {
    min_capacity = 1
    max_capacity = 3
  }

  depends_on = [aws_appautoscaling_scheduled_action.web_night]
}