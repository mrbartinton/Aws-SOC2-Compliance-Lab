variable "name_prefix" {
  type = string
}

variable "kms_key_arn" {
  description = "KMS key from the logging module"
  type        = string
}

variable "log_bucket_name" {
  type = string
}

variable "log_bucket_arn" {
  type = string
}

variable "cloudtrail_log_group_name" {
  type = string
}

variable "alert_email" {
  description = "Email that receives security alerts. Confirm the SNS subscription email after apply."
  type        = string
}

variable "config_recording_frequency" {
  description = "CONTINUOUS for live drift drills, DAILY to lower AWS Config cost"
  type        = string
  default     = "CONTINUOUS"

  validation {
    condition     = contains(["CONTINUOUS", "DAILY"], var.config_recording_frequency)
    error_message = "Must be CONTINUOUS or DAILY."
  }
}

# Feature flags. Defaults fit an AWS "new experience" Free plan project account,
# where GuardDuty, Security Hub and multi-region features are not available.
variable "enable_guardduty" {
  type    = bool
  default = false
}

variable "enable_securityhub" {
  type    = bool
  default = false
}

variable "multi_region_trail" {
  type    = bool
  default = false
}

variable "check_root_mfa" {
  description = "Project accounts have an AWS-managed root user you cannot sign in as, so this rule cannot be satisfied there"
  type        = bool
  default     = false
}
