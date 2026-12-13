# Values computed once and reused across files.
locals {
  name = "${var.project}-${var.environment}" # e.g. retirewell-dev

  azs = slice(data.aws_availability_zones.available.names, 0, 2) # two AZs for high availability

  # Postgres connection string WITHOUT the password. The password is injected
  # from Secrets Manager as PGPASSWORD, which the Postgres driver reads itself.
  database_url = "postgresql://${aws_db_instance.main.username}@${aws_db_instance.main.address}:5432/${aws_db_instance.main.db_name}?sslmode=require"

  # Just the names, with no links to other resources. ECR uses this so that
  # building the image repos never drags in the database (services below
  # references the DB address). Must match the keys of services.
  service_names = toset(["web", "accounts", "contributions", "portfolio", "projections"])

  python_health = ["CMD", "python", "-c", "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2).status == 200 else 1)"]

  # One entry per container. ECR, logs, task definitions and services are all
  # generated from this map with for_each.
  services = {
    web = {
      port          = 8080
      cpu           = 256
      memory        = 512
      db            = false
      desired_count = 1
      health        = ["CMD-SHELL", "wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1"]
      env           = {}
    }
    accounts = {
      port          = 8000
      cpu           = 256
      memory        = 512
      desired_count = 2
      db            = true
      health        = local.python_health
      env           = { DATABASE_URL = local.database_url }
    }
    contributions = {
      port          = 8000
      cpu           = 256
      memory        = 512
      desired_count = 1
      db            = true
      health        = local.python_health
      env = {
        DATABASE_URL = local.database_url
        ACCOUNTS_URL = "http://accounts:8000"
      }
    }
    portfolio = {
      port          = 8000
      cpu           = 256
      memory        = 512
      desired_count = 1
      db            = true
      health        = local.python_health
      env           = { DATABASE_URL = local.database_url }
    }
    projections = {
      port          = 8000
      cpu           = 512
      memory        = 1024
      desired_count = 1
      db            = false
      health        = local.python_health
      env = {
        ACCOUNTS_URL      = "http://accounts:8000"
        CONTRIBUTIONS_URL = "http://contributions:8000"
        PORTFOLIO_URL     = "http://portfolio:8000"
      }
    }
  }

  backend_services = { for k, v in local.services : k => v if k != "web" }
}
