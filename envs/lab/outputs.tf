output "log_bucket" {
  value = module.logging.log_bucket_name
}

output "cloudtrail_arn" {
  value = module.logging.cloudtrail_arn
}

output "security_alerts_topic" {
  value = module.detection.security_alerts_topic_arn
}

output "config_rules" {
  value = module.detection.config_rule_names
}

output "auditor_role_arn" {
  value = module.governance.auditor_role_arn
}

output "customer_data_bucket" {
  value = module.workload.data_bucket_name
}

output "app_instance_id" {
  value = module.workload.app_instance_id
}

output "vanta_role_arn" {
  value = try(module.vanta_access[0].role_arn, null)
}
