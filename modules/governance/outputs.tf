output "auditor_role_arn" {
  value = aws_iam_role.auditor.arn
}

output "access_analyzer_arn" {
  value = try(aws_accessanalyzer_analyzer.account[0].arn, null)
}
