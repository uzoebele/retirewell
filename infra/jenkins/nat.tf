# NAT gateway: Jenkins needs to reach OUT (OS patches, Jenkins plugins,
# GitHub, ECR), but nothing on the internet may start a connection IN.
#
# One NAT gateway to keep costs down. A full production setup has one per AZ,
# so an AZ outage can't cut the other AZ off from the internet.

resource "aws_eip" "nat" {
  domain = "vpc"
  tags   = { Name = "${local.name}-nat" }
}

resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id
  tags          = { Name = local.name }

  depends_on = [aws_internet_gateway.main]
}
