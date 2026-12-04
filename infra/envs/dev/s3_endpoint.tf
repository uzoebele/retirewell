# Free S3 gateway endpoint: a private shortcut from the app subnets to S3.
# ECR stores image layers in S3, so image pulls skip the paid NAT gateway and
# the traffic stays on the AWS network.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.app.id]

  tags = { Name = "${local.name}-s3" }
}
