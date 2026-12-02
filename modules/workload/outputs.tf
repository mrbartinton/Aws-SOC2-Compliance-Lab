output "data_bucket_name" {
  value = aws_s3_bucket.data.id
}

output "data_bucket_arn" {
  value = aws_s3_bucket.data.arn
}

output "backup_vault_name" {
  value = aws_backup_vault.main.name
}

output "app_instance_id" {
  value = try(aws_instance.app[0].id, null)
}
