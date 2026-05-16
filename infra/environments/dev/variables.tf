variable "aws_region" {
  type    = string
  default = "eu-central-1"
}

variable "environment" {
  type    = string
  default = "dev"
}

variable "ecr_webhook_repo_name" {
  type    = string
  default = "telegram-bot-webhook-lambda"
}

variable "webhook_lambda_name" {
  type    = string
  default = "telegram-bot-webhook"
}

variable "tg_token" {
  type      = string
  sensitive = true
}

variable "tg_webhook_secret" {
  type      = string
  sensitive = true
}
