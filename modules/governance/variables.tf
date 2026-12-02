variable "name_prefix" {
  type = string
}

variable "alert_email" {
  type = string
}

variable "monthly_budget_usd" {
  description = "Monthly cost budget in USD. Alerts at 50, 80 and 100 percent."
  type        = number
  default     = 20
}

variable "enable_access_analyzer" {
  description = "IAM Access Analyzer is not available in AWS new-experience project accounts"
  type        = bool
  default     = false
}

variable "auditor_require_mfa" {
  description = "Require aws:MultiFactorAuthPresent to assume the auditor role (classic accounts with IAM users)"
  type        = bool
  default     = false
}
