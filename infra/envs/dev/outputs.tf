output "alb_dns_name" {
  description = "Load balancer address. Point your domain's DNS record (CNAME/alias) here."
  value       = aws_lb.main.dns_name
}

output "app_url" {
  description = "Where users open the app (after the DNS record points at the load balancer)."
  value       = "https://${var.app_domain}"
}

output "grafana_url" {
  description = "Grafana (Cognito login first, then Grafana's own login: user admin)."
  value       = "https://${local.grafana_domain}"
}

output "grafana_admin_secret" {
  description = "Secrets Manager secret holding Grafana's admin password (the value itself is never output)."
  value       = aws_secretsmanager_secret.grafana_admin.name
}

output "ecs_cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "db_endpoint" {
  description = "RDS hostname (private; reachable only from the app subnets)."
  value       = aws_db_instance.main.address
}

output "redis_endpoint" {
  description = "Redis primary endpoint (TLS on port 6379; password in Secrets Manager)."
  value       = aws_elasticache_replication_group.main.primary_endpoint_address
}

output "cognito_login_domain" {
  value = "https://${aws_cognito_user_pool_domain.main.domain}.auth.${var.aws_region}.amazoncognito.com"
}

output "db_secret_arn" {
  description = "Secrets Manager secret holding the DB password (the value itself is never output)."
  value       = aws_db_instance.main.master_user_secret[0].secret_arn
}
