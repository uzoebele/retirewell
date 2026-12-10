# Daily snapshots of the JENKINS_HOME disk, kept for 7 days, using Amazon Data
# Lifecycle Manager (DLM). If the disk is lost or Jenkins gets corrupted, we
# restore yesterday's snapshot instead of rebuilding every job by hand.

data "aws_iam_policy_document" "dlm_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["dlm.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "dlm" {
  name               = "${local.name}-dlm"
  assume_role_policy = data.aws_iam_policy_document.dlm_assume.json
}

resource "aws_iam_role_policy_attachment" "dlm" {
  role       = aws_iam_role.dlm.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSDataLifecycleManagerServiceRole"
}

resource "aws_dlm_lifecycle_policy" "jenkins_home" {
  description        = "Daily snapshots of JENKINS_HOME - keep 7 days" # letters, digits, spaces, _ and - only
  execution_role_arn = aws_iam_role.dlm.arn
  state              = "ENABLED"

  policy_details {
    resource_types = ["VOLUME"]
    target_tags    = { Backup = "jenkins-daily" }

    schedule {
      name = "daily-keep-7"

      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["03:00"] # UTC, quiet hours
      }

      retain_rule {
        count = 7
      }

      copy_tags = true
    }
  }
}
