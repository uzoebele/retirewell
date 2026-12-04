# Where Terraform keeps the dev environment's state: the bucket built in infra/bootstrap.
# The backend block is read before anything else, so it cannot use variables.
terraform {
  backend "s3" {
    bucket       = "retirewell-tfstate-669977209932"
    key          = "dev/terraform.tfstate" # prod will use prod/terraform.tfstate
    region       = "eu-west-2"             # pinned: never depend on the machine running it
    encrypt      = true                    # second layer; the bucket also encrypts by default
    use_lockfile = true                    # S3 native locking: one apply at a time
  }
}
