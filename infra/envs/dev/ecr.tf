# The image repositories live in their own stack (infra/ecr), so destroying
# dev never deletes our images. Dev only LOOKS THEM UP here (a data source
# reads, it never creates or deletes). Apply infra/ecr before dev.

data "aws_ecr_repository" "svc" {
  for_each = local.service_names
  name     = "${var.project}/${each.key}"
}
