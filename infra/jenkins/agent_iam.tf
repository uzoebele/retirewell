# The agent's IAM role. The agent runs `terraform apply` on the dev
# environment, so it needs to change almost everything dev is made of:
# ECS, load balancer, RDS, Redis, Cognito, WAF, Route 53, logs, ECR, S3 state.
#
#   PowerUserAccess     -> every service EXCEPT IAM and Organizations
#   IAMReadOnlyAccess   -> terraform plan must read dev's roles
#   agent_dev_roles     -> change ONLY roles named retirewell-dev-*
#
# The agent cannot edit its own role (retirewell-jenkins-agent), so it can't
# simply grant itself admin. Not airtight: it can still strengthen a dev role
# and run a task with it. Closing that needs a permissions boundary on dev's
# roles (prod hardening).

data "aws_iam_policy_document" "agent_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "agent" {
  name               = "${local.name}-agent"
  assume_role_policy = data.aws_iam_policy_document.agent_assume.json
}

resource "aws_iam_role_policy_attachment" "agent_power_user" {
  role       = aws_iam_role.agent.name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

resource "aws_iam_role_policy_attachment" "agent_iam_read" {
  role       = aws_iam_role.agent.name
  policy_arn = "arn:aws:iam::aws:policy/IAMReadOnlyAccess"
}

# Dev's Terraform creates roles, puts inline policies on them, attaches AWS
# managed policies, and hands roles to ECS (PassRole).
data "aws_iam_policy_document" "agent_dev_roles" {
  statement {
    actions = [
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:UpdateRole",
      "iam:UpdateRoleDescription",
      "iam:UpdateAssumeRolePolicy",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:PutRolePolicy",
      "iam:DeleteRolePolicy",
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
      "iam:PassRole",
    ]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/retirewell-dev-*"]
  }
}

data "aws_caller_identity" "current" {}

resource "aws_iam_role_policy" "agent_dev_roles" {
  name   = "${local.name}-agent-dev-roles"
  role   = aws_iam_role.agent.id
  policy = data.aws_iam_policy_document.agent_dev_roles.json
}

# AWS-managed: same as the controller, so we can open SSM sessions to it.
resource "aws_iam_role_policy_attachment" "agent_ssm" {
  role       = aws_iam_role.agent.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# The agent reads its Jenkins connection secret from Parameter Store at boot,
# so the secret never sits in git or in EC2 user data. (PowerUser covers this
# too; kept explicit so the agent still boots if PowerUser is ever removed.)
data "aws_iam_policy_document" "agent_secret" {
  statement {
    actions   = ["ssm:GetParameter"]
    resources = ["arn:aws:ssm:${var.aws_region}:*:parameter/retirewell/jenkins/agent-secret"]
  }
}

resource "aws_iam_role_policy" "agent_secret" {
  name   = "${local.name}-agent-secret"
  role   = aws_iam_role.agent.id
  policy = data.aws_iam_policy_document.agent_secret.json
}

resource "aws_iam_instance_profile" "agent" {
  name = "${local.name}-agent"
  role = aws_iam_role.agent.name
}
