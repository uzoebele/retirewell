variable "aws_region" {
  description = "Region for the repositories. Must match the environments that pull from them."
  type        = string
}

variable "project" {
  description = "Project name, used in repository names (project/service) and tags."
  type        = string
}

variable "services" {
  description = "One repository per service. Must match the service names in envs/dev."
  type        = set(string)
}
