output "repository_urls" {
  description = "Where CI pushes each service's image, and where ECS pulls it from."
  value       = { for k, repo in aws_ecr_repository.svc : k => repo.repository_url }
}
