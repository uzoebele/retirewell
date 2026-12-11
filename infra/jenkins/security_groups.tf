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

# Allow agents to reach the controller on 8080: they download agent.jar and
# connect over WebSocket on the same port (Jenkins' TCP port 50000 is off).
resource "aws_vpc_security_group_ingress_rule" "controller_agent" {
  security_group_id            = aws_security_group.controller.id
  referenced_security_group_id = aws_security_group.agent.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
  description                  = "Agents: agent.jar download + WebSocket"
}

# The agent's firewall.
#
# INBOUND:  nothing. It doesn't accept connections; it reaches out to the
#           controller on port 8080 to ask for work. (SSM can reach it too.)
# OUTBOUND: HTTPS (OS patches, Docker Hub, ECR, AWS APIs).
#           Also outbound 8080 to controller (WebSocket).

resource "aws_security_group" "agent" {
  name        = "${local.name}-agent"
  description = "Jenkins agent: no inbound, outbound to controller + HTTPS"
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_egress_rule" "agent_controller" {
  security_group_id            = aws_security_group.agent.id
  referenced_security_group_id = aws_security_group.controller.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
  description                  = "WebSocket: connect to controller"
}

resource "aws_vpc_security_group_egress_rule" "agent_https" {
  security_group_id = aws_security_group.agent.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS out: patches, Docker Hub, ECR, AWS APIs"
}
