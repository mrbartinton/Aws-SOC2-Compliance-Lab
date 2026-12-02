# Continuous monitoring: AWS Config + rules, GuardDuty, Security Hub CSPM, alerting.
# SOC 2: CC4.1 (monitoring activities), CC7.1 (configuration monitoring), CC7.2, CC7.3 (incident evaluation)

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  partition  = data.aws_partition.current.partition
}

# ---------------------------------------------------------------------------
# Alert topic
# ---------------------------------------------------------------------------
resource "aws_sns_topic" "security_alerts" {
  name              = "${var.name_prefix}-security-alerts"
  kms_master_key_id = var.kms_key_arn
}

data "aws_iam_policy_document" "alerts_topic" {
  statement {
    sid       = "AllowEventBridgeAndAlarms"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.security_alerts.arn]
    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com", "cloudwatch.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_sns_topic_policy" "security_alerts" {
  arn    = aws_sns_topic.security_alerts.arn
  policy = data.aws_iam_policy_document.alerts_topic.json
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.security_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# ---------------------------------------------------------------------------
# AWS Config
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "config_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "config" {
  name               = "${var.name_prefix}-aws-config"
  assume_role_policy = data.aws_iam_policy_document.config_assume.json
}

resource "aws_iam_role_policy_attachment" "config_managed" {
  role       = aws_iam_role.config.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/service-role/AWS_ConfigRole"
}

data "aws_iam_policy_document" "config_delivery" {
  statement {
    actions   = ["s3:PutObject", "s3:PutObjectAcl"]
    resources = ["${var.log_bucket_arn}/config/AWSLogs/${local.account_id}/*"]
  }
  statement {
    actions   = ["s3:GetBucketAcl", "s3:ListBucket"]
    resources = [var.log_bucket_arn]
  }
  statement {
    actions   = ["kms:GenerateDataKey", "kms:Decrypt"]
    resources = [var.kms_key_arn]
  }
}

resource "aws_iam_role_policy" "config_delivery" {
  name   = "config-delivery"
  role   = aws_iam_role.config.id
  policy = data.aws_iam_policy_document.config_delivery.json
}

resource "aws_config_configuration_recorder" "main" {
  name     = "${var.name_prefix}-recorder"
  role_arn = aws_iam_role.config.arn

  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }

  recording_mode {
    recording_frequency = var.config_recording_frequency
  }
}

resource "aws_config_delivery_channel" "main" {
  name           = "${var.name_prefix}-delivery"
  s3_bucket_name = var.log_bucket_name
  s3_key_prefix  = "config"
  s3_kms_key_arn = var.kms_key_arn

  snapshot_delivery_properties {
    delivery_frequency = "TwentyFour_Hours"
  }

  depends_on = [aws_config_configuration_recorder.main]
}

resource "aws_config_configuration_recorder_status" "main" {
  name       = aws_config_configuration_recorder.main.name
  is_enabled = true
  depends_on = [aws_config_delivery_channel.main]
}

# Managed rules, each tagged with the SOC 2 criterion it evidences.
# "on" = false drops a rule that cannot pass in this account type (see variables.tf).
locals {
  config_rules = {
    "cloudtrail-enabled"             = { id = "CLOUD_TRAIL_ENABLED", soc2 = "CC7.2", on = true }
    "multi-region-cloudtrail"        = { id = "MULTI_REGION_CLOUD_TRAIL_ENABLED", soc2 = "CC7.2", on = var.multi_region_trail }
    "cloudtrail-log-file-validation" = { id = "CLOUD_TRAIL_LOG_FILE_VALIDATION_ENABLED", soc2 = "CC7.2", on = true }
    "cloudtrail-encryption"          = { id = "CLOUD_TRAIL_ENCRYPTION_ENABLED", soc2 = "CC6.1", on = true }
    "root-account-mfa"               = { id = "ROOT_ACCOUNT_MFA_ENABLED", soc2 = "CC6.1", on = var.check_root_mfa }
    "iam-root-access-key"            = { id = "IAM_ROOT_ACCESS_KEY_CHECK", soc2 = "CC6.1", on = true }
    "iam-user-console-mfa"           = { id = "MFA_ENABLED_FOR_IAM_CONSOLE_ACCESS", soc2 = "CC6.1", on = true }
    "iam-password-policy"            = { id = "IAM_PASSWORD_POLICY", soc2 = "CC6.1", on = true }
    "access-keys-rotated"            = { id = "ACCESS_KEYS_ROTATED", soc2 = "CC6.2", on = true }
    "kms-key-rotation"               = { id = "CMK_BACKING_KEY_ROTATION_ENABLED", soc2 = "CC6.1", on = true }
    "s3-public-read-prohibited"      = { id = "S3_BUCKET_PUBLIC_READ_PROHIBITED", soc2 = "CC6.6", on = true }
    "s3-public-write-prohibited"     = { id = "S3_BUCKET_PUBLIC_WRITE_PROHIBITED", soc2 = "CC6.6", on = true }
    "s3-sse-enabled"                 = { id = "S3_BUCKET_SERVER_SIDE_ENCRYPTION_ENABLED", soc2 = "CC6.1", on = true }
    "s3-versioning-enabled"          = { id = "S3_BUCKET_VERSIONING_ENABLED", soc2 = "A1.2", on = true }
    "ebs-encryption-by-default"      = { id = "EC2_EBS_ENCRYPTION_BY_DEFAULT", soc2 = "CC6.1", on = true }
    "encrypted-volumes"              = { id = "ENCRYPTED_VOLUMES", soc2 = "CC6.1", on = true }
    "ec2-imdsv2"                     = { id = "EC2_IMDSV2_CHECK", soc2 = "CC6.6", on = true }
    "restricted-ssh"                 = { id = "INCOMING_SSH_DISABLED", soc2 = "CC6.6", on = true }
    "vpc-default-sg-closed"          = { id = "VPC_DEFAULT_SECURITY_GROUP_CLOSED", soc2 = "CC6.6", on = true }
    "vpc-flow-logs-enabled"          = { id = "VPC_FLOW_LOGS_ENABLED", soc2 = "CC7.2", on = true }
    "cloudwatch-log-group-encrypted" = { id = "CLOUDWATCH_LOG_GROUP_ENCRYPTED", soc2 = "CC6.1", on = true }
    "guardduty-enabled"              = { id = "GUARDDUTY_ENABLED_CENTRALIZED", soc2 = "CC7.2", on = var.enable_guardduty }
    "securityhub-enabled"            = { id = "SECURITYHUB_ENABLED", soc2 = "CC7.1", on = var.enable_securityhub }
  }
  active_config_rules = { for k, v in local.config_rules : k => v if v.on }
}

resource "aws_config_config_rule" "managed" {
  for_each    = local.active_config_rules
  name        = "${var.name_prefix}-${each.key}"
  description = "SOC 2 ${each.value.soc2} evidence: ${each.value.id}"

  source {
    owner             = "AWS"
    source_identifier = each.value.id
  }

  tags = {
    Soc2Criterion = each.value.soc2
  }

  depends_on = [aws_config_configuration_recorder_status.main]
}

# ---------------------------------------------------------------------------
# GuardDuty
# ---------------------------------------------------------------------------
resource "aws_guardduty_detector" "main" {
  count = var.enable_guardduty ? 1 : 0
  #checkov:skip=CKV2_AWS_3:Standalone account by design. Joining AWS Organizations would end Free Tier credits.
  enable                       = true
  finding_publishing_frequency = "FIFTEEN_MINUTES"
}

resource "aws_guardduty_detector_feature" "s3_data_events" {
  count       = var.enable_guardduty ? 1 : 0
  detector_id = aws_guardduty_detector.main[0].id
  name        = "S3_DATA_EVENTS"
  status      = "ENABLED"
}

# ---------------------------------------------------------------------------
# Security Hub CSPM + standards
# ---------------------------------------------------------------------------
resource "aws_securityhub_account" "main" {
  count                     = var.enable_securityhub ? 1 : 0
  enable_default_standards  = false
  control_finding_generator = "SECURITY_CONTROL"
  auto_enable_controls      = true
}

resource "aws_securityhub_standards_subscription" "fsbp" {
  count         = var.enable_securityhub ? 1 : 0
  standards_arn = "arn:${local.partition}:securityhub:${local.region}::standards/aws-foundational-security-best-practices/v/1.0.0"
  depends_on    = [aws_securityhub_account.main]
}

resource "aws_securityhub_standards_subscription" "cis" {
  count         = var.enable_securityhub ? 1 : 0
  standards_arn = "arn:${local.partition}:securityhub:${local.region}::standards/cis-aws-foundations-benchmark/v/3.0.0"
  depends_on    = [aws_securityhub_account.main]
}

# ---------------------------------------------------------------------------
# Alert routing: high-severity findings -> SNS email
# ---------------------------------------------------------------------------
resource "aws_cloudwatch_event_rule" "guardduty_high" {
  count       = var.enable_guardduty ? 1 : 0
  name        = "${var.name_prefix}-guardduty-high"
  description = "GuardDuty findings with severity 7.0 or higher"
  event_pattern = jsonencode({
    source        = ["aws.guardduty"]
    "detail-type" = ["GuardDuty Finding"]
    detail = {
      severity = [{ numeric = [">=", 7] }]
    }
  })
}

resource "aws_cloudwatch_event_target" "guardduty_high" {
  count = var.enable_guardduty ? 1 : 0
  rule  = aws_cloudwatch_event_rule.guardduty_high[0].name
  arn   = aws_sns_topic.security_alerts.arn
}

resource "aws_cloudwatch_event_rule" "securityhub_critical" {
  count       = var.enable_securityhub ? 1 : 0
  name        = "${var.name_prefix}-securityhub-critical"
  description = "New CRITICAL or HIGH Security Hub findings"
  event_pattern = jsonencode({
    source        = ["aws.securityhub"]
    "detail-type" = ["Security Hub Findings - Imported"]
    detail = {
      findings = {
        Severity    = { Label = ["CRITICAL", "HIGH"] }
        Workflow    = { Status = ["NEW"] }
        RecordState = ["ACTIVE"]
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "securityhub_critical" {
  count = var.enable_securityhub ? 1 : 0
  rule  = aws_cloudwatch_event_rule.securityhub_critical[0].name
  arn   = aws_sns_topic.security_alerts.arn
}

resource "aws_cloudwatch_event_rule" "config_noncompliant" {
  name        = "${var.name_prefix}-config-noncompliant"
  description = "Any SOC 2 lab Config rule flips to NON_COMPLIANT"
  event_pattern = jsonencode({
    source        = ["aws.config"]
    "detail-type" = ["Config Rules Compliance Change"]
    detail = {
      configRuleName = [{ prefix = "${var.name_prefix}-" }]
      newEvaluationResult = {
        complianceType = ["NON_COMPLIANT"]
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "config_noncompliant" {
  rule = aws_cloudwatch_event_rule.config_noncompliant.name
  arn  = aws_sns_topic.security_alerts.arn
}

# ---------------------------------------------------------------------------
# CloudTrail metric filters + alarms (root usage, unauthorized API calls)
# ---------------------------------------------------------------------------
locals {
  metric_filters = {
    "root-account-usage" = {
      pattern = "{ $.userIdentity.type = \"Root\" && $.userIdentity.invokedBy NOT EXISTS && $.eventType != \"AwsServiceEvent\" }"
      desc    = "Root account was used"
    }
    "unauthorized-api-calls" = {
      pattern = "{ ($.errorCode = \"*UnauthorizedOperation\") || ($.errorCode = \"AccessDenied*\") }"
      desc    = "Unauthorized API calls detected"
    }
    "console-login-no-mfa" = {
      pattern = "{ ($.eventName = \"ConsoleLogin\") && ($.additionalEventData.MFAUsed != \"Yes\") && ($.userIdentity.type = \"IAMUser\") && ($.responseElements.ConsoleLogin = \"Success\") }"
      desc    = "Console sign-in without MFA"
    }
  }
}

resource "aws_cloudwatch_log_metric_filter" "trail" {
  for_each       = local.metric_filters
  name           = "${var.name_prefix}-${each.key}"
  log_group_name = var.cloudtrail_log_group_name
  pattern        = each.value.pattern

  metric_transformation {
    name      = each.key
    namespace = "${var.name_prefix}/CloudTrailMetrics"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "trail" {
  for_each            = local.metric_filters
  alarm_name          = "${var.name_prefix}-${each.key}"
  alarm_description   = each.value.desc
  namespace           = "${var.name_prefix}/CloudTrailMetrics"
  metric_name         = each.key
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.security_alerts.arn]

  depends_on = [aws_cloudwatch_log_metric_filter.trail]
}
