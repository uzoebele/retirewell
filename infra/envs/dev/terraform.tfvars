# Values for the dev environment. Safe to commit: no secrets here, ever.
aws_region  = "eu-west-2"
project     = "retirewell"
environment = "dev"

vpc_cidr = "10.0.0.0/16"

# The wildcard certificate in ACM (eu-west-2) covers any one-level subdomain.
hosted_zone        = "migrationent-lab.click"
certificate_domain = "*.migrationent-lab.click"
app_domain         = "retirewell-dev.migrationent-lab.click"

# The image version running in dev: a commit SHA the pipeline pushed to ECR.
# Git is the source of truth, so deploying = changing this line in a PR.
# Don't edit it by hand: after each push to ECR, CI's bot opens that PR.
image_tag = "32e299f"

desired_count     = 1
db_instance_class = "db.t4g.micro"
db_multi_az       = false
redis_node_type   = "cache.t4g.micro"

# Slack alerts. IDs are not secrets: they can't be used to post without the
# connector, which only our AWS account controls.
slack_workspace_id = "T0CPGT50FDG"
slack_channel_id   = "C0CPLQ9G2RJ" # #retirewell-alerts

# Dev runs Valkey (open-source Redis fork, ~20% cheaper). Prod will run Redis OSS.
cache_engine         = "valkey"
cache_engine_version = "8.0"
