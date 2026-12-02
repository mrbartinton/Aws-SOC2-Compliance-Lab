variable "vanta_aws_account_id" {
  description = "Vanta's AWS account ID, shown in the Vanta AWS connection screen"
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.vanta_aws_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "external_id" {
  description = "External ID Vanta generates for your workspace"
  type        = string
  sensitive   = true
}

variable "role_name" {
  description = "Role name Vanta expects (it shows the expected name in its setup screen)"
  type        = string
  default     = "vanta-auditor"
}

variable "additional_policy_json" {
  description = "Optional extra read permissions JSON from Vanta's setup screen"
  type        = string
  default     = ""
}
