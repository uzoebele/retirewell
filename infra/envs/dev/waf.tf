# WAF (Web Application Firewall) in front of the load balancer. It inspects
# every request and blocks common attacks before they reach our containers.
#
# Tip for prod: start new rules in "count" mode, check what they WOULD block,
# then switch to block, so legitimate users aren't cut off.

resource "aws_wafv2_web_acl" "main" {
  name  = local.name
  scope = "REGIONAL" # REGIONAL = for load balancers (CLOUDFRONT is the other scope)

  default_action {
    allow {} # allow anything no rule blocks
  }

  # 1. AWS core rules: SQL injection, cross-site scripting, bad paths, etc.
  rule {
    name     = "aws-common"
    priority = 1

    override_action {
      none {} # use the rule group's own block decisions
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesCommonRuleSet"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-common"
      sampled_requests_enabled   = true
    }
  }

  # 2. Known malicious inputs (e.g. Log4j exploit patterns).
  rule {
    name     = "aws-known-bad-inputs"
    priority = 2

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-known-bad-inputs"
      sampled_requests_enabled   = true
    }
  }

  # 3. IP addresses AWS has flagged as malicious (bots, scanners).
  rule {
    name     = "aws-ip-reputation"
    priority = 3

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesAmazonIpReputationList"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-ip-reputation"
      sampled_requests_enabled   = true
    }
  }

  # 4. Rate limit: block any single IP sending more than 1000 requests per 5 minutes.
  rule {
    name     = "rate-limit-per-ip"
    priority = 4

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = 1000
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-per-ip"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = local.name
    sampled_requests_enabled   = true
  }
}

resource "aws_wafv2_web_acl_association" "alb" {
  resource_arn = aws_lb.main.arn
  web_acl_arn  = aws_wafv2_web_acl.main.arn
}
