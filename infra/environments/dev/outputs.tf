output "ecr_webhook_repository_url" {
  value = module.webhook_lambda.ecr_webhook_repository_url
}

output "webhook_function_name" {
  value = module.webhook_lambda.webhook_function_name
}

output "webhook_url" {
  description = "Full webhook URL to register with Telegram."
  value       = module.webhook_lambda.webhook_url
}

output "secret_arn" {
  value = module.webhook_lambda.secret_arn
}

output "api_gw_log_group_name" {
  value = module.webhook_lambda.api_gw_log_group_name
}
