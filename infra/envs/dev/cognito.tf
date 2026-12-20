# Cognito: user login for RetireWell.
#
# The load balancer enforces it (see alb.tf): anyone not logged in is sent to
# the Cognito login page before their request ever reaches our containers.
# No application code changes needed.

data "aws_caller_identity" "current" {}

resource "aws_cognito_user_pool" "main" {
  name = local.name

  username_attributes      = ["email"] # users log in with their email
  auto_verified_attributes = ["email"]

  # Financial app: only admins create accounts; no public sign-up.
  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length                   = 12
    require_lowercase                = true
    require_uppercase                = true
    require_numbers                  = true
    require_symbols                  = true
    temporary_password_validity_days = 3
  }

  # Multi-factor authentication with an authenticator app.
  mfa_configuration = "OPTIONAL" # prod: "ON"
  software_token_mfa_configuration {
    enabled = true
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  deletion_protection = var.environment == "prod" ? "ACTIVE" : "INACTIVE"
}

# Hosted login page: https://<prefix>.auth.eu-west-2.amazoncognito.com
# The prefix must be unique across AWS, so it includes the account ID.
resource "aws_cognito_user_pool_domain" "main" {
  domain       = "${local.name}-${data.aws_caller_identity.current.account_id}"
  user_pool_id = aws_cognito_user_pool.main.id
}

# The "app" the load balancer logs users into.
resource "aws_cognito_user_pool_client" "alb" {
  name         = "${local.name}-alb"
  user_pool_id = aws_cognito_user_pool.main.id

  generate_secret                      = true # the load balancer requires a client secret
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email"]
  supported_identity_providers         = ["COGNITO"]

  # Where Cognito sends users back after login: a fixed path the ALB handles.
  # One per site behind the login: the app and Grafana.
  callback_urls = [
    "https://${var.app_domain}/oauth2/idpresponse",
    "https://${local.grafana_domain}/oauth2/idpresponse",
  ]

  prevent_user_existence_errors = "ENABLED" # don't reveal which emails have accounts
}
