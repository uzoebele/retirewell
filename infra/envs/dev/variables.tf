# Inputs for this environment. Values are set in terraform.tfvars.

variable "aws_region" {
  description = "AWS region to deploy into (must match the ACM certificate's region)."
  type        = string
}

variable "project" {
  description = "Project name, used in resource names and tags."
  type        = string
}

variable "environment" {
  description = "Environment name: dev or prod."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be \"dev\" or \"prod\"."
  }
}

variable "vpc_cidr" {
  description = "IP range for the VPC."
  type        = string
}

variable "certificate_domain" {
  description = "Domain name on the existing ACM certificate in this region, exactly as ACM shows it (e.g. *.example.com)."
  type        = string
}

variable "hosted_zone" {
  description = "Existing public Route 53 hosted zone that holds the app's DNS record (e.g. example.com)."
  type        = string
}

variable "app_domain" {
  description = "The address users type for this environment. Must be covered by the certificate (e.g. retirewell-dev.example.com)."
  type        = string
}

variable "image_tag" {
  description = "Image tag to deploy for every service. Jenkins passes the Git commit SHA."
  type        = string
}

variable "desired_count" {
  description = "Number of running tasks per service."
  type        = number
  default     = 1
}

variable "db_instance_class" {
  description = "RDS instance size."
  type        = string
  default     = "db.t4g.micro"
}

variable "redis_node_type" {
  description = "ElastiCache node size."
  type        = string
  default     = "cache.t4g.micro"
}

variable "cache_engine" {
  description = "Cache engine: valkey or redis (Redis OSS). Both speak the same protocol."
  type        = string

  validation {
    condition     = contains(["valkey", "redis"], var.cache_engine)
    error_message = "cache_engine must be \"valkey\" or \"redis\"."
  }
}

variable "cache_engine_version" {
  description = "Engine version, e.g. 8.0 for Valkey or 7.1 for Redis OSS."
  type        = string
}

variable "alert_email" {
  description = "Email that receives CloudWatch alarms. Leave empty for none. Set via TF_VAR_alert_email, not tfvars (the repo is public)."
  type        = string
  default     = ""
}

variable "slack_workspace_id" {
  description = "Slack workspace (team) ID authorised in the AWS chat connector console, starts with T."
  type        = string
}

variable "slack_channel_id" {
  description = "Slack channel ID for alerts, starts with C. In Slack: channel name > About > bottom of the panel."
  type        = string
}

variable "chatbot_region" {
  description = "Region for the Slack connector config. Its API isn't available in every region (not eu-west-2)."
  type        = string
  default     = "us-east-2"
}

variable "db_multi_az" {
  description = "Keep a standby database in a second AZ (recommended for prod)."
  type        = bool
  default     = false
}
