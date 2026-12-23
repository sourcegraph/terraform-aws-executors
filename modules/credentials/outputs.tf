output "metric_writer_user_name" {
  value       = aws_iam_user.metric_writer.name
  description = "The name of the Metrics Writer IAM user."
}

output "metric_writer_access_key_id" {
  value       = one(aws_iam_access_key.metric_writer[*].id)
  description = "The ID of the Metrics Writer Service Account. Null when create_access_key is false."
}

output "metric_writer_secret_key" {
  value       = one(aws_iam_access_key.metric_writer[*].secret)
  description = "The secret key of the Metrics Writer Service Account. Null when create_access_key is false."
  sensitive   = true
}
