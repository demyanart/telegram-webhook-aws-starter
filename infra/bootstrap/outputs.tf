output "state_bucket_name" {
  description = "Name of the S3 bucket holding Terraform state. Plug into infra/environments/dev/backend.tf."
  value       = aws_s3_bucket.tf_state.bucket
}
