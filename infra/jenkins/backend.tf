# Jenkins has its own state file, separate from dev: destroying or breaking
# the dev environment can never touch the CI/CD server, and vice versa.
terraform {
  backend "s3" {
    bucket       = "retirewell-tfstate-669977209932"
    key          = "jenkins/terraform.tfstate"
    region       = "eu-west-2"
    encrypt      = true
    use_lockfile = true
  }
}
