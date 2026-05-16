module "webhook_lambda" {
  source = "../../modules/webhook-lambda"

  environment = var.environment
  aws_region  = var.aws_region

  ecr_webhook_repo_name = var.ecr_webhook_repo_name
  webhook_lambda_name   = var.webhook_lambda_name

  tg_token          = var.tg_token
  tg_webhook_secret = var.tg_webhook_secret
}
