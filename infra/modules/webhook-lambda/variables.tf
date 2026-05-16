variable "aws_region" {
  type    = string
  default = "eu-central-1"
}

variable "environment" {
  type        = string
  description = "Environment name (dev, staging, prod)."
}

variable "ecr_webhook_repo_name" {
  type        = string
  default     = "telegram-bot-webhook-lambda"
  description = "ECR repository name for the Lambda image."
}

variable "webhook_lambda_name" {
  type        = string
  default     = "telegram-bot-webhook"
  description = "Lambda function name. Also used as the prefix for the Secrets Manager secret (<name>/config)."
}

variable "iam_role_name" {
  type        = string
  default     = "telegram_webhook_lambda_role"
  description = "IAM role name. Must be unique per AWS account; override when deploying multiple instances of this module."
}

variable "api_gw_name" {
  type        = string
  default     = "telegram_webhook_gw"
  description = "API Gateway HTTP API name."
}

variable "route_key" {
  type        = string
  default     = "POST /tg-webhook"
  description = "API Gateway route key for the Telegram webhook."
}

variable "lambda_memory_size" {
  type    = number
  default = 256
}

variable "lambda_timeout" {
  type        = number
  default     = 15
  description = "Lambda timeout in seconds. Telegram expects a webhook response within ~10s, so keep this <= 15."
}

variable "lambda_architecture" {
  type    = string
  default = "arm64"
}

variable "log_retention_days" {
  type    = number
  default = 30
}

variable "tg_token" {
  type        = string
  description = "Initial seed for the Telegram bot token, stored in Secrets Manager. Rotations after first apply happen in the AWS console — Terraform ignores future changes (lifecycle.ignore_changes)."
  sensitive   = true
}

variable "tg_webhook_secret" {
  type        = string
  description = "Initial seed for the Telegram secret_token header. Rotations after first apply happen in the AWS console. Telegram allows only [A-Za-z0-9_-]; base64 with +/ characters is rejected."
  sensitive   = true
}
