variable "region" {
  description = "New-experience project accounts are pinned to one Region. US contact addresses get us-east-2."
  type        = string
  default     = "us-east-2"
}

# --- Account-type flags -------------------------------------------------------
# Defaults fit an AWS "new experience" Free plan project account.
# For a classic account (Sign up for AWS, advanced), set all five to true.
variable "enable_guardduty" {
  type    = bool
  default = false
}

variable "enable_securityhub" {
  type    = bool
  default = false
}

variable "enable_access_analyzer" {
  type    = bool
  default = false
}

variable "multi_region_trail" {
  type    = bool
  default = false
}

variable "check_root_mfa" {
  type    = bool
  default = false
}

variable "name_prefix" {
  description = "Short lowercase prefix for every resource name"
  type        = string
  default     = "soc2lab"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,15}$", var.name_prefix))
    error_message = "3 to 16 chars, lowercase letters, digits, hyphens."
  }
}

variable "owner" {
  description = "Your name or handle, used in the Owner tag"
  type        = string
}

variable "github_repo" {
  description = "owner/repo, used in tags"
  type        = string
}

variable "alert_email" {
  type = string
}

variable "monthly_budget_usd" {
  type    = number
  default = 20
}

variable "log_retention_days" {
  type    = number
  default = 365
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "config_recording_frequency" {
  type    = string
  default = "CONTINUOUS"
}

variable "enable_ec2_workload" {
  type    = bool
  default = false
}

variable "teardown_mode" {
  description = "Set true only right before terraform destroy, so non-empty buckets can be removed"
  type        = bool
  default     = false
}

# --- Vanta (fill these during Phase 6) ---
variable "enable_vanta_role" {
  type    = bool
  default = false
}

variable "vanta_aws_account_id" {
  type    = string
  default = "000000000000"
}

variable "vanta_external_id" {
  type      = string
  default   = ""
  sensitive = true
}

variable "vanta_role_name" {
  type    = string
  default = "vanta-auditor"
}

variable "vanta_additional_policy_json" {
  type    = string
  default = ""
}
