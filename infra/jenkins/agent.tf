# THE JENKINS AGENT (the "cook"): a build machine that runs jobs.
#
# It lives in private subnet [1] (AZ b), so if AZ a goes down, we can still
# build. The agent reaches out to the controller on port 50000 (JNLP).
#
# It has Docker (to build images) and Terraform (to deploy).

resource "aws_instance" "agent" {
  ami                    = data.aws_ssm_parameter.al2023.value
  instance_type          = var.agent_instance_type
  subnet_id              = aws_subnet.private[1].id
  vpc_security_group_ids = [aws_security_group.agent.id]
  iam_instance_profile   = aws_iam_instance_profile.agent.name

  associate_public_ip_address = false # private only

  metadata_options {
    http_tokens                 = "required" # IMDSv2
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 30 # agent needs more disk for Docker images
    encrypted   = true
  }

  user_data = templatefile("${path.module}/agent_user_data.sh.tftpl", {
    controller_ip = aws_instance.controller.private_ip
    aws_region    = var.aws_region
  })

  tags = { Name = "${local.name}-agent" }

  lifecycle {
    ignore_changes = [ami]
  }
}
