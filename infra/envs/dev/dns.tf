# DNS: point the app's address at the load balancer.
# The hosted zone already exists (Route 53 created it when the domain was
# registered), so we look it up instead of creating it.

data "aws_route53_zone" "main" {
  name         = var.hosted_zone
  private_zone = false
}

# Alias record: like a CNAME, but AWS-native. Free to query, works at any
# level, and follows the ALB if its IP addresses change.
resource "aws_route53_record" "app" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = var.app_domain
  type    = "A"

  alias {
    name                   = aws_lb.main.dns_name
    zone_id                = aws_lb.main.zone_id
    evaluate_target_health = true
  }
}
