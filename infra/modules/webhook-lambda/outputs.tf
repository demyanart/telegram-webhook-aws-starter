output "ecr_webhook_repository_url" {
  description = "ECR repository URL for the Lambda image."
  value       = aws_ecr_repository.webhook_lambda_image.repository_url
}

output "webhook_function_name" {
  description = "Lambda function name."
  value       = aws_lambda_function.webhook_lambda.function_name
}

output "base_url" {
  description = "Base URL for the API Gateway stage."
  value       = aws_apigatewayv2_stage.lambda.invoke_url
}

output "webhook_url" {
  description = "Full Telegram webhook URL. Pass this to setWebhook."
  value       = "${aws_apigatewayv2_stage.lambda.invoke_url}${trimprefix(var.route_key, "POST ")}"
}

output "iam_role_arn" {
  description = "Lambda execution role ARN — reusable by sibling Lambdas that need the same secret access."
  value       = aws_iam_role.lambda_role.arn
}

output "secret_arn" {
  description = "Secrets Manager ARN holding the app config JSON. The Lambda already receives this as APP_CONFIG_SECRET_ARN."
  value       = aws_secretsmanager_secret.app_config.arn
}

output "api_gw_log_group_name" {
  description = "CloudWatch log group name for API Gateway access logs."
  value       = aws_cloudwatch_log_group.api_gw.name
}
