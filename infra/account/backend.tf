# Account-wide resources (one per AWS account, shared by dev and prod) get
# their own state file, so destroying an environment can never touch them.
terraform {
  backend "s3" {
    bucket       = "retirewell-tfstate-669977209932"
    key          = "account/terraform.tfstate"
    region       = "eu-west-2"
    encrypt      = true
    use_lockfile = true
  }
}
