# The agent's IAM role. It runs builds, so it needs permissions:
# - ECR: push images
# - Terraform state: read/write S3
# - IAM: pass roles to containers (ECS)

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

# Agent runs builds, so it needs ECR push.
data "aws_iam_policy_document" "agent_ecr" {
  statement {
    actions = [
      "ecr:GetAuthorizationToken",
      "ecr:BatchCheckLayerAvailability",
      "ecr:GetDownloadUrlForLayer",
      "ecr:PutImage",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "agent_ecr" {
  name   = "${local.name}-agent-ecr"
  role   = aws_iam_role.agent.id
  policy = data.aws_iam_policy_document.agent_ecr.json
}

# Agent runs Terraform deploys, so it needs state access and ECS permissions.
data "aws_iam_policy_document" "agent_terraform" {
  statement {
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:ListBucket",
      "dynamodb:DescribeTable",
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:DeleteItem",
    ]
    resources = [
      "arn:aws:s3:::retirewell-tfstate-*",
      "arn:aws:s3:::retirewell-tfstate-*/*",
      "arn:aws:dynamodb:*:*:table/terraform-lock",
    ]
  }

  statement {
    actions = [
      "ecs:*",
      "ec2:*",
      "elasticloadbalancing:*",
      "rds:*",
      "autoscaling:*",
      "cloudwatch:*",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "agent_terraform" {
  name   = "${local.name}-agent-terraform"
  role   = aws_iam_role.agent.id
  policy = data.aws_iam_policy_document.agent_terraform.json
}

# Agent runs in a container, so it needs to pass roles to ECS tasks.
data "aws_iam_policy_document" "agent_iam_pass_role" {
  statement {
    actions = ["iam:PassRole"]
    resources = [
      "arn:aws:iam::*:role/retirewell-*",
    ]
  }
}

resource "aws_iam_role_policy" "agent_iam_pass_role" {
  name   = "${local.name}-agent-iam-pass-role"
  role   = aws_iam_role.agent.id
  policy = data.aws_iam_policy_document.agent_iam_pass_role.json
}

# AWS-managed: same as the controller, so we can open SSM sessions to it.
resource "aws_iam_role_policy_attachment" "agent_ssm" {
  role       = aws_iam_role.agent.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# The agent reads its Jenkins connection secret from Parameter Store at boot,
# so the secret never sits in git or in EC2 user data.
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
