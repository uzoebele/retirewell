# Image repositories get their own state file, so destroying an environment
# can never delete our images. Built once, kept forever (like bootstrap and
# account). Apply order: bootstrap -> account -> ecr -> envs/dev.
terraform {
  backend "s3" {
    bucket       = "retirewell-tfstate-669977209932"
    key          = "ecr/terraform.tfstate"
    region       = "eu-west-2"
    encrypt      = true
    use_lockfile = true
  }
}
