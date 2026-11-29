output "s3_bucket_name" {
  value = aws_s3_bucket.uploads.bucket
}

output "dynamodb_table_name" {
  value = aws_dynamodb_table.files.name
}

output "aws_region" {
  value = "eu-north-1"
}

output "azure_backend_access_key_id" {
  value     = aws_iam_access_key.azure_backend_key.id
  sensitive = true
}

output "azure_backend_secret_access_key" {
  value     = aws_iam_access_key.azure_backend_key.secret
  sensitive = true
}