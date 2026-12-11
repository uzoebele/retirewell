variable "aws_region" {
  description = "AWS region for the Jenkins (tooling) stack."
  type        = string
}

variable "project" {
  description = "Project name, used in resource names and tags."
  type        = string
}

variable "environment" {
  description = "Which environment this is. CI/CD lives in its own 'tooling' environment, not dev or prod."
  type        = string
}

variable "vpc_cidr" {
  description = "Address range of the tooling VPC. Must not overlap with the app VPCs (dev uses 10.0.0.0/16)."
  type        = string
}

variable "controller_instance_type" {
  description = "EC2 size for the Jenkins controller. It runs no builds, so it can stay small."
  type        = string
}

variable "jenkins_home_size_gb" {
  description = "Size of the separate disk that holds JENKINS_HOME (jobs, config, build history)."
  type        = number
}

variable "agent_instance_type" {
  description = "EC2 size for the Jenkins agent. It runs builds (Docker, Terraform), so it needs more CPU."
  type        = string
}
