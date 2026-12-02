# One-time bootstrap, run locally with local state:
#   1. Remote state bucket (versioned, encrypted, TLS-only, native S3 locking)
#   2. GitHub Actions OIDC provider + two roles (plan on PRs, apply on main)
# SOC 2: CC8.1 (change management), CC6.1 (no long-lived CI credentials)

terraform {
  required_version = ">= 1.11.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

variable "region" {
  type    = string
  default = "us-east-2"
}

variable "enable_github_oidc" {
  description = "Create the GitHub OIDC provider and CI roles. Project accounts on the Free plan block iam:*Provider*, so leave false there."
  type        = bool
  default     = false
}

variable "name_prefix" {
  type    = string
  default = "soc2lab"
}

variable "allow_state_bucket_destroy" {
  description = "Set true only during final teardown so the versioned state bucket can be deleted"
  type        = bool
  default     = false
}

variable "github_repo" {
  description = "owner/repo of your GitHub repository"
  type        = string
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project   = var.name_prefix
      ManagedBy = "terraform-bootstrap"
    }
  }
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
}

# ---------------------------------------------------------------------------
# State bucket
# ---------------------------------------------------------------------------
resource "aws_s3_bucket" "state" {
  #checkov:skip=CKV_AWS_18:State bucket access is captured by CloudTrail. Access logs not needed in lab.
  #checkov:skip=CKV_AWS_144:Single-region lab.
  #checkov:skip=CKV2_AWS_62:No notifications needed.
  #checkov:skip=CKV_AWS_145:SSE-S3 used so bootstrap has no KMS dependency.
  bucket        = "${var.name_prefix}-tfstate-${local.account_id}"
  force_destroy = var.allow_state_bucket_destroy
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 90
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "state_tls" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket     = aws_s3_bucket.state.id
  policy     = data.aws_iam_policy_document.state_tls.json
  depends_on = [aws_s3_bucket_public_access_block.state]
}

# ---------------------------------------------------------------------------
# GitHub OIDC
# ---------------------------------------------------------------------------
resource "aws_iam_openid_connect_provider" "github" {
  count          = var.enable_github_oidc ? 1 : 0
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "plan_trust" {
  count = var.enable_github_oidc ? 1 : 0
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github[0].arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_repo}:pull_request",
        "repo:${var.github_repo}:ref:refs/heads/main",
      ]
    }
  }
}

resource "aws_iam_role" "plan" {
  count              = var.enable_github_oidc ? 1 : 0
  name               = "${var.name_prefix}-github-plan"
  description        = "Read-only role GitHub Actions uses for terraform plan on pull requests"
  assume_role_policy = data.aws_iam_policy_document.plan_trust[0].json
}

resource "aws_iam_role_policy_attachment" "plan_readonly" {
  count      = var.enable_github_oidc ? 1 : 0
  role       = aws_iam_role.plan[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "state_rw" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/*"]
  }
}

resource "aws_iam_role_policy" "plan_state" {
  count  = var.enable_github_oidc ? 1 : 0
  name   = "terraform-state-access"
  role   = aws_iam_role.plan[0].id
  policy = data.aws_iam_policy_document.state_rw.json
}

# Apply role: only the "lab" GitHub environment (protected by required reviewers) can assume it
data "aws_iam_policy_document" "apply_trust" {
  count = var.enable_github_oidc ? 1 : 0
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github[0].arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repo}:environment:lab"]
    }
  }
}

resource "aws_iam_role" "apply" {
  #checkov:skip=CKV_AWS_274:Lab apply role needs broad rights to manage IAM, KMS, Config. Gated by GitHub environment approval.
  count              = var.enable_github_oidc ? 1 : 0
  name               = "${var.name_prefix}-github-apply"
  description        = "Role GitHub Actions uses for terraform apply after approval in the lab environment"
  assume_role_policy = data.aws_iam_policy_document.apply_trust[0].json
}

resource "aws_iam_role_policy_attachment" "apply_admin" {
  count      = var.enable_github_oidc ? 1 : 0
  role       = aws_iam_role.apply[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AdministratorAccess"
}

output "state_bucket" {
  value = aws_s3_bucket.state.id
}

output "plan_role_arn" {
  value = try(aws_iam_role.plan[0].arn, null)
}

output "apply_role_arn" {
  value = try(aws_iam_role.apply[0].arn, null)
}
