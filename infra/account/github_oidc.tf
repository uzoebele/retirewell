# GitHub Actions -> AWS login with OIDC: no access keys stored anywhere.
# GitHub hands the pipeline a short-lived token; AWS swaps it for temporary
# credentials, but only if the token says it comes from our repo's main branch.
#
# Account-wide on purpose: an account has one OIDC provider per issuer, and
# ECR will be shared by dev and prod ("build once, promote everywhere").

# 1. "AWS trusts tokens signed by GitHub." Only one per account is allowed,
#    and this account already has one, created and owned by the earlier EKS
#    lab's Terraform. So we look it up (data) instead of creating it: one owner.
#    If the EKS lab is ever destroyed, the provider goes with it; then turn this
#    back into a resource with client_id_list = ["sts.amazonaws.com"].
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

# 2. WHO may wear the CI badge: only GitHub tokens from our repo, on main.
data "aws_iam_policy_document" "github_ci_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # The token's "sub" stamp names the repo and branch it came from.
    # Pull requests from feature branches don't match, so they can't push.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repo}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "github_ci" {
  name                 = "${var.project}-github-ci"
  description          = "Assumed by GitHub Actions (main branch only) to push images to ECR."
  assume_role_policy   = data.aws_iam_policy_document.github_ci_assume.json
  max_session_duration = 3600 # 1 hour, the default and the minimum
}

# 3. WHAT the badge allows: push images to our repos, nothing else.
#    (Deploy permissions get added when we build the CD stage.)
data "aws_iam_policy_document" "github_ci" {
  # Logging in to ECR. AWS doesn't let you scope this one to a repo.
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "PushToOurRepos"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:DescribeImages",
      "ecr:DescribeImageScanFindings",
    ]
    resources = ["arn:aws:ecr:${var.aws_region}:${local.account_id}:repository/${var.project}/*"]
  }
}

resource "aws_iam_role_policy" "github_ci" {
  name   = "push-images"
  role   = aws_iam_role.github_ci.id
  policy = data.aws_iam_policy_document.github_ci.json
}
