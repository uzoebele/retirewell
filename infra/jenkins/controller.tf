# THE JENKINS CONTROLLER (the "manager"): the Jenkins web UI, the job list,
# the credentials. It runs NO builds itself; agents do that.
#
# Two disks:
#   root disk         the operating system. Disposable.
#   jenkins_home disk all of Jenkins' data (jobs, config, history). A separate
#                     volume, so the controller can be rebuilt or patched by
#                     replacement without losing anything.

# Always the latest patched Amazon Linux 2023, published by AWS in SSM.
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_ebs_volume" "jenkins_home" {
  availability_zone = aws_subnet.private[0].availability_zone # must match the instance
  size              = var.jenkins_home_size_gb
  type              = "gp3"
  encrypted         = true

  tags = {
    Name   = "${local.name}-home"
    Backup = "jenkins-daily" # picked up by the snapshot policy in backups.tf
  }

  # This disk IS Jenkins. Terraform must never delete it by accident.
  lifecycle {
    prevent_destroy = false
  }
}

resource "aws_instance" "controller" {
  ami                    = data.aws_ssm_parameter.al2023.value
  instance_type          = var.controller_instance_type
  subnet_id              = aws_subnet.private[0].id
  vpc_security_group_ids = [aws_security_group.controller.id]
  iam_instance_profile   = aws_iam_instance_profile.controller.name

  associate_public_ip_address = false # private only

  # IMDSv2 only: blocks a classic credential-theft trick (SSRF against the
  # instance metadata service).
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  # First-boot script: patch, install Java + Jenkins, mount the data disk.
  user_data = templatefile("${path.module}/controller_user_data.sh.tftpl", {
    # The data disk shows up as /dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_vol...
    volume_id = replace(aws_ebs_volume.jenkins_home.id, "-", "")
  })

  tags = { Name = "${local.name}-controller" }

  lifecycle {
    # A new AMI is published every few weeks. Don't rebuild the controller
    # just because of that; patching is a deliberate, planned change.
    ignore_changes = [ami]
  }
}

resource "aws_volume_attachment" "jenkins_home" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.jenkins_home.id
  instance_id = aws_instance.controller.id
}
