output "role_arn" {
  description = "Paste this ARN back into Vanta to finish the connection"
  value       = aws_iam_role.vanta.arn
}
