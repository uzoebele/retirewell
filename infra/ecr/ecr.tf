# One private image repository per service: retirewell/web, retirewell/accounts, ...
# Shared by every environment: build the image once, deploy the SAME image to
# dev and later prod ("build once, promote everywhere").

resource "aws_ecr_repository" "svc" {
  for_each = var.services

  name                 = "${var.project}/${each.key}"
  image_tag_mutability = "IMMUTABLE" # a tag can never be overwritten: what was tested is what runs
  force_delete         = false       # never delete a repo that still holds images

  # No per-repo scan setting: scanning is ENHANCED for the whole registry
  # (below), which replaces basic scan-on-push.

  encryption_configuration {
    encryption_type = "AES256"
  }

  # Safety net: terraform destroy refuses to delete the repos.
  lifecycle {
    prevent_destroy = true
  }
}

# Enhanced scanning (Amazon Inspector), set once for the whole registry.
# Checks OS packages AND app libraries (Python, ...), and keeps re-scanning
# stored images when new CVEs are published. Not free: Inspector bills per
# image scanned and per re-scan. Removing this resource sets the registry back
# to basic scanning.
resource "aws_ecr_registry_scanning_configuration" "main" {
  scan_type = "ENHANCED"

  rule {
    scan_frequency = "CONTINUOUS_SCAN"
    repository_filter {
      filter      = "${var.project}/*"
      filter_type = "WILDCARD"
    }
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
