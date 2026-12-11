# One private image repository per service: retirewell/web, retirewell/accounts, ...
#
# Note: when prod arrives, ECR should move to a shared stack so dev and prod
# deploy the SAME image ("build once, promote everywhere").

resource "aws_ecr_repository" "svc" {
  for_each = local.service_names

  name                 = "${var.project}/${each.key}"
  image_tag_mutability = "IMMUTABLE" # a tag can never be overwritten: what was tested is what runs
  force_delete         = var.environment == "dev"

  image_scanning_configuration {
    scan_on_push = true # basic vulnerability scan on every push
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

# Keep the last 20 images per repo; older ones are deleted to control cost.
resource "aws_ecr_lifecycle_policy" "svc" {
  for_each   = aws_ecr_repository.svc
  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the last 20 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 20
      }
      action = { type = "expire" }
    }]
  })
}
