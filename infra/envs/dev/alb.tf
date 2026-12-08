# Application Load Balancer: the only thing exposed to the internet.
# HTTP is redirected to HTTPS; HTTPS uses the ACM certificate in this region.

resource "aws_lb" "main" {
  name                       = local.name
  load_balancer_type         = "application"
  internal                   = false
  security_groups            = [aws_security_group.alb.id]
  subnets                    = aws_subnet.public[*].id
  drop_invalid_header_fields = true # reject malformed headers (request-smuggling defence)
}

# Targets are task IPs (Fargate has no EC2 instances to point at).
resource "aws_lb_target_group" "web" {
  name                 = "${local.name}-web"
  port                 = 8080
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = aws_vpc.main.id
  deregistration_delay = 30 # let in-flight requests finish during deploys

  health_check {
    path                = "/healthz"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

# Blue/green: "web" above is BLUE, this twin is GREEN. CodeDeploy starts the
# new version here, then flips the listener from one to the other.
resource "aws_lb_target_group" "web_green" {
  name                 = "${local.name}-web-green"
  port                 = 8080
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = aws_vpc.main.id
  deregistration_delay = 30

  health_check {
    path                = "/healthz"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

# Look up the existing certificate instead of hardcoding its ARN.
data "aws_acm_certificate" "main" {
  domain      = var.certificate_domain
  statuses    = ["ISSUED"]
  most_recent = true
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06" # TLS 1.2+ only
  certificate_arn   = data.aws_acm_certificate.main.arn

  # Never used in practice: the "/*" rule below catches every request.
  # Blue/green needs real listener RULES it can edit, not the default action.
  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "Not found"
      status_code  = "404"
    }
  }
}

# PRODUCTION rule: every request. Blue/green flips this rule from blue to green.
resource "aws_lb_listener_rule" "web" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  # Step 1: make sure the user is logged in with Cognito (see cognito.tf).
  action {
    type  = "authenticate-cognito"
    order = 1

    authenticate_cognito {
      user_pool_arn              = aws_cognito_user_pool.main.arn
      user_pool_client_id        = aws_cognito_user_pool_client.alb.id
      user_pool_domain           = aws_cognito_user_pool_domain.main.domain
      on_unauthenticated_request = "authenticate" # send them to the login page
      session_timeout            = 3600           # 1 hour, then log in again
    }
  }

  # Step 2: logged in, so pass the request on. Blue gets 100%, green 0%,
  # until ECS shifts the weights during a deploy.
  action {
    type  = "forward"
    order = 2

    forward {
      target_group {
        arn    = aws_lb_target_group.web.arn
        weight = 100
      }
      target_group {
        arn    = aws_lb_target_group.web_green.arn
        weight = 0
      }
    }
  }

  condition {
    path_pattern {
      values = ["/*"]
    }
  }

  # ECS changes the weights on every deploy; don't let Terraform undo that.
  lifecycle {
    ignore_changes = [action]
  }
}

# TEST rule. /healthz skips login, so the pipeline's smoke test (GitHub
# Actions or Jenkins) and uptime monitors can check the app without a user
# account. During a blue/green deploy ECS points this rule at green FIRST,
# so /healthz shows the new version before any customer gets it.
resource "aws_lb_listener_rule" "healthz_no_auth" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 1

  action {
    type = "forward"

    forward {
      target_group {
        arn    = aws_lb_target_group.web.arn
        weight = 100
      }
      target_group {
        arn    = aws_lb_target_group.web_green.arn
        weight = 0
      }
    }
  }

  condition {
    path_pattern {
      values = ["/healthz"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}
