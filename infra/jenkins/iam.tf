# The controller's IAM role. Least privilege: the controller runs no builds,
# so it gets NO permissions to ECR, ECS or Terraform state. It only needs SSM,
# so we can open a session to it without SSH. Build permissions will go on
# the agent's role instead.

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "controller" {
  name               = "${local.name}-controller"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

# AWS-managed: lets the SSM agent register the instance and accept sessions.
resource "aws_iam_role_policy_attachment" "controller_ssm" {
  role       = aws_iam_role.controller.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# An EC2 instance can't hold a role directly; it holds an instance profile
# that wraps the role.
resource "aws_iam_instance_profile" "controller" {
  name = "${local.name}-controller"
  role = aws_iam_role.controller.name
}
