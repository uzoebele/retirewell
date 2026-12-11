# Values for the Jenkins (tooling) stack. Safe to commit: no secrets here, ever.
aws_region  = "eu-west-2"
project     = "retirewell"
environment = "tooling"

vpc_cidr = "10.20.0.0/16" # dev is 10.0.0.0/16: no overlap, so they could be peered later

controller_instance_type = "t3.medium" # 2 vCPU, 4 GB: enough for the UI, no builds
agent_instance_type      = "t3.small"  # 2 vCPU, 2 GB: enough for Docker builds and Terraform
jenkins_home_size_gb     = 30
