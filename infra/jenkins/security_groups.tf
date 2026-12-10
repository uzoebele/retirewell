# The controller's firewall.
#
# INBOUND:  nothing. No SSH, no port 8080 from anywhere. People reach the
#           Jenkins UI through SSM Session Manager port forwarding, which
#           rides on the outbound connection the SSM agent already makes.
#           (The agent-to-controller rule is added when the agent exists.)
# OUTBOUND: HTTPS only (OS patches, Jenkins plugins, GitHub, SSM, ECR).

resource "aws_security_group" "controller" {
  name        = "${local.name}-controller"
  description = "Jenkins controller: no inbound, HTTPS out only"
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_egress_rule" "controller_https" {
  security_group_id = aws_security_group.controller.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS out: patches, plugins, GitHub, SSM"
}
