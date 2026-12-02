output "security_alerts_topic_arn" {
  value = aws_sns_topic.security_alerts.arn
}

output "guardduty_detector_id" {
  value = try(aws_guardduty_detector.main[0].id, null)
}

output "config_rule_names" {
  value = [for r in aws_config_config_rule.managed : r.name]
}
