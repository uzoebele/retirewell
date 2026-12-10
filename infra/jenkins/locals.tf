locals {
  name = "${var.project}-jenkins" # retirewell-jenkins

  # Two Availability Zones, like dev.
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}
