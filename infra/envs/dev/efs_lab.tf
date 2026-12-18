# EFS lab: a shared folder that survives when tasks stop.
# Run the task TWICE. The 2nd run should still see the 1st run's line.
# Lab only: delete this file when done.

# 1) The file system = the USB drive.
resource "aws_efs_file_system" "lab" {
  encrypted = true
  tags      = { Name = "${local.name}-efs-lab" }
}

# 3) The door: EFS listens on port 2049 (NFS). Only app tasks may knock.
resource "aws_security_group" "efs_lab" {
  name        = "${local.name}-efs-lab"
  description = "EFS lab: NFS from app tasks"
  vpc_id      = aws_vpc.main.id
}

resource "aws_vpc_security_group_ingress_rule" "efs_from_app" {
  security_group_id            = aws_security_group.efs_lab.id
  referenced_security_group_id = aws_security_group.app.id
  from_port                    = 2049
  to_port                      = 2049
  ip_protocol                  = "tcp"
  description                  = "NFS from app tasks"
}

# 2) Mount targets = one plug socket per AZ, in the data subnets.
resource "aws_efs_mount_target" "lab" {
  count           = length(aws_subnet.data)
  file_system_id  = aws_efs_file_system.lab.id
  subnet_id       = aws_subnet.data[count.index].id
  security_groups = [aws_security_group.efs_lab.id]
}

resource "aws_cloudwatch_log_group" "efs_lab" {
  name              = "/ecs/${local.name}/efs-lab"
  retention_in_days = 1
}

# The task: plug in the drive at /data, add a line, print the whole file.
resource "aws_ecs_task_definition" "efs_lab" {
  family                   = "${local.name}-efs-lab"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn

  # The task "plugs in" the drive here...
  volume {
    name = "shared"
    efs_volume_configuration {
      file_system_id     = aws_efs_file_system.lab.id
      transit_encryption = "ENABLED"
    }
  }

  container_definitions = jsonencode([{
    name      = "app"
    image     = "public.ecr.aws/docker/library/busybox:latest"
    essential = true
    command   = ["sh", "-c", "echo visit at $(date) >> /data/visits.txt; echo '--- visits.txt ---'; cat /data/visits.txt"]

    # ...and the container sees it at /data.
    mountPoints = [{ sourceVolume = "shared", containerPath = "/data" }]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.efs_lab.name
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "efs"
      }
    }
  }])

  depends_on = [aws_efs_mount_target.lab]
}
