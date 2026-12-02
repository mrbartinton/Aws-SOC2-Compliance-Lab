# Sample in-scope "system": a customer data bucket, AWS Backup, and an optional EC2 host.
# SOC 2: CC6.1 (encryption), C1.1 (confidential data), A1.2 (backup and recovery)

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
}

# ---------------------------------------------------------------------------
# Customer data bucket (data classification: confidential)
# ---------------------------------------------------------------------------
resource "aws_s3_bucket" "data" {
  #checkov:skip=CKV_AWS_144:Single-region lab. Recovery covered by AWS Backup below.
  #checkov:skip=CKV2_AWS_62:Event notifications not needed for sample data.
  #checkov:skip=CKV_AWS_18:Object-level access is recorded as CloudTrail S3 data events (logging module), which work with SSE-KMS. Server access logs cannot target a KMS-encrypted bucket.
  bucket        = "${var.name_prefix}-customer-data-${local.account_id}"
  force_destroy = var.force_destroy

  tags = {
    DataClassification = "confidential"
    backup             = "daily"
  }
}

resource "aws_s3_bucket_ownership_controls" "data" {
  bucket = aws_s3_bucket.data.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "data" {
  bucket                  = aws_s3_bucket.data.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "data" {
  bucket = aws_s3_bucket.data.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "data" {
  bucket = aws_s3_bucket.data.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "data" {
  bucket = aws_s3_bucket.data.id

  rule {
    id     = "expire-old-versions"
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

data "aws_iam_policy_document" "data_bucket" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.data.arn, "${aws_s3_bucket.data.arn}/*"]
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

resource "aws_s3_bucket_policy" "data" {
  bucket     = aws_s3_bucket.data.id
  policy     = data.aws_iam_policy_document.data_bucket.json
  depends_on = [aws_s3_bucket_public_access_block.data]
}

# ---------------------------------------------------------------------------
# AWS Backup: daily backups of anything tagged backup=daily, kept 35 days
# ---------------------------------------------------------------------------
resource "aws_backup_vault" "main" {
  #checkov:skip=CKV_AWS_166:Uses the AWS managed Backup key to avoid cross-service key policy work in a lab.
  name          = "${var.name_prefix}-vault"
  force_destroy = var.force_destroy
}

resource "aws_backup_plan" "daily" {
  name = "${var.name_prefix}-daily"

  rule {
    rule_name         = "daily-35d"
    target_vault_name = aws_backup_vault.main.name
    schedule          = "cron(0 7 * * ? *)"

    lifecycle {
      delete_after = 35
    }
  }
}

data "aws_iam_policy_document" "backup_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["backup.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "backup" {
  name               = "${var.name_prefix}-aws-backup"
  assume_role_policy = data.aws_iam_policy_document.backup_assume.json
}

resource "aws_iam_role_policy_attachment" "backup" {
  for_each = toset([
    "service-role/AWSBackupServiceRolePolicyForBackup",
    "service-role/AWSBackupServiceRolePolicyForRestores",
    "AWSBackupServiceRolePolicyForS3Backup",
    "AWSBackupServiceRolePolicyForS3Restore",
  ])
  role       = aws_iam_role.backup.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/${each.value}"
}

resource "aws_backup_selection" "tagged" {
  name         = "${var.name_prefix}-tagged-daily"
  plan_id      = aws_backup_plan.daily.id
  iam_role_arn = aws_iam_role.backup.arn

  selection_tag {
    type  = "STRINGEQUALS"
    key   = "backup"
    value = "daily"
  }
}

# ---------------------------------------------------------------------------
# Optional EC2 host (off by default to save cost)
# Reached through SSM Session Manager only. No SSH, no inbound rules.
# ---------------------------------------------------------------------------
data "aws_ssm_parameter" "al2023_arm" {
  count = var.enable_ec2 ? 1 : 0
  name  = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

resource "aws_security_group" "app" {
  count       = var.enable_ec2 ? 1 : 0
  name        = "${var.name_prefix}-app"
  description = "Sample app host. No inbound. HTTPS egress only for SSM and patching."
  vpc_id      = var.vpc_id

  # Empty list makes Terraform own ingress, so any console-added rule shows as drift and is removed on apply
  ingress = []

  egress {
    description = "HTTPS out for SSM, package repos"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "app" {
  count              = var.enable_ec2 ? 1 : 0
  name               = "${var.name_prefix}-app-instance"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "app_ssm" {
  count      = var.enable_ec2 ? 1 : 0
  role       = aws_iam_role.app[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "app" {
  count = var.enable_ec2 ? 1 : 0
  name  = "${var.name_prefix}-app-instance"
  role  = aws_iam_role.app[0].name
}

resource "aws_instance" "app" {
  #checkov:skip=CKV_AWS_88:Public IP needed for SSM because the lab has no NAT gateway or VPC endpoints. No inbound rules exist.
  #checkov:skip=CKV_AWS_126:Detailed monitoring adds cost. Basic 5-minute metrics are enough for the lab.
  count                       = var.enable_ec2 ? 1 : 0
  ami                         = data.aws_ssm_parameter.al2023_arm[0].value
  instance_type               = "t4g.micro"
  subnet_id                   = var.public_subnet_id
  vpc_security_group_ids      = [aws_security_group.app[0].id]
  iam_instance_profile        = aws_iam_instance_profile.app[0].name
  associate_public_ip_address = true
  ebs_optimized               = true

  metadata_options {
    http_tokens                 = "required"
    http_endpoint               = "enabled"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
    volume_size = 8
  }

  tags = {
    Name   = "${var.name_prefix}-app"
    backup = "daily"
  }
}
