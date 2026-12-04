# The VPC's door to the internet. Used by the public subnets (route_tables.tf).
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = local.name }
}
