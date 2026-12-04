# NAT gateway: a one-way door. Private ECS tasks can reach OUT (to pull images,
# fetch secrets), but nothing on the internet can start a connection IN.
#
# Dev uses ONE NAT gateway to save money. Prod should have one per AZ so an AZ
# outage can't cut off the other AZ.

# Static public IP for the NAT gateway.
resource "aws_eip" "nat" {
  domain = "vpc"
  tags   = { Name = "${local.name}-nat" }
}

resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id # lives in a public subnet
  tags          = { Name = local.name }

  depends_on = [aws_internet_gateway.main]
}
