variable "name_prefix" {
  description = "Prefix for resource names, e.g. soc2lab"
  type        = string
}

variable "log_retention_days" {
  description = "Days to keep audit logs before expiry. SOC 2 auditors commonly expect at least 365."
  type        = number
  default     = 365
}

variable "s3_data_event_bucket_arns" {
  description = "Bucket ARNs whose object reads and writes CloudTrail records as data events"
  type        = list(string)
  default     = []
}

variable "force_destroy" {
  description = "Allow terraform destroy to delete a non-empty log bucket. Keep false outside of teardown."
  type        = bool
  default     = false
}

variable "multi_region_trail" {
  description = "Multi-region trails are not supported in AWS new-experience project accounts"
  type        = bool
  default     = false
}
