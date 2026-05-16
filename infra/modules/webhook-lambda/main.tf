data "aws_iam_policy_document" "assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "lambda_role" {
  name               = var.iam_role_name
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
}

resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# All Lambda config lives in one JSON Secrets Manager secret so the function makes
# a single GetSecretValue call on cold start. Seeded from terraform.tfvars on the
# first apply; subsequent rotations happen in the Secrets Manager console without
# producing plan drift (lifecycle.ignore_changes covers both the JSON payload and
# the AWSCURRENT version pointer).
resource "aws_secretsmanager_secret" "app_config" {
  name                    = "${var.webhook_lambda_name}/config"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "app_config" {
  secret_id = aws_secretsmanager_secret.app_config.id
  secret_string = jsonencode({
    tg_token          = var.tg_token
    tg_webhook_secret = var.tg_webhook_secret
  })

  lifecycle {
    ignore_changes = [secret_string, version_stages]
  }
}

data "aws_iam_policy_document" "secrets_read" {
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.app_config.arn]
  }
}

resource "aws_iam_role_policy" "secrets_read" {
  name   = "${var.webhook_lambda_name}-secrets-read"
  role   = aws_iam_role.lambda_role.id
  policy = data.aws_iam_policy_document.secrets_read.json
}

resource "aws_ecr_repository" "webhook_lambda_image" {
  name                 = var.ecr_webhook_repo_name
  image_tag_mutability = "MUTABLE"

  encryption_configuration {
    encryption_type = "KMS"
  }
}

resource "aws_lambda_function" "webhook_lambda" {
  function_name = var.webhook_lambda_name
  role          = aws_iam_role.lambda_role.arn
  package_type  = "Image"
  image_uri     = "${aws_ecr_repository.webhook_lambda_image.repository_url}:latest"

  memory_size = var.lambda_memory_size
  timeout     = var.lambda_timeout

  architectures = [var.lambda_architecture]

  environment {
    variables = {
      APP_CONFIG_SECRET_ARN = aws_secretsmanager_secret.app_config.arn
    }
  }
}

resource "aws_cloudwatch_log_group" "webhook_logs" {
  name              = "/aws/lambda/${aws_lambda_function.webhook_lambda.function_name}"
  retention_in_days = var.log_retention_days
}

resource "aws_apigatewayv2_api" "lambda" {
  name          = var.api_gw_name
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_stage" "lambda" {
  api_id = aws_apigatewayv2_api.lambda.id

  name        = "serverless_lambda_stage"
  auto_deploy = true

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_gw.arn

    format = jsonencode({
      requestId               = "$context.requestId"
      sourceIp                = "$context.identity.sourceIp"
      requestTime             = "$context.requestTime"
      protocol                = "$context.protocol"
      httpMethod              = "$context.httpMethod"
      resourcePath            = "$context.resourcePath"
      routeKey                = "$context.routeKey"
      status                  = "$context.status"
      responseLength          = "$context.responseLength"
      integrationErrorMessage = "$context.integrationErrorMessage"
    })
  }
}

resource "aws_apigatewayv2_integration" "telegram" {
  api_id             = aws_apigatewayv2_api.lambda.id
  integration_uri    = aws_lambda_function.webhook_lambda.invoke_arn
  integration_type   = "AWS_PROXY"
  integration_method = "POST"
}

resource "aws_apigatewayv2_route" "telegram" {
  api_id    = aws_apigatewayv2_api.lambda.id
  route_key = var.route_key
  target    = "integrations/${aws_apigatewayv2_integration.telegram.id}"
}

resource "aws_cloudwatch_log_group" "api_gw" {
  name              = "/aws/api_gw/${aws_apigatewayv2_api.lambda.name}"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_permission" "api_gw" {
  statement_id  = "AllowExecutionFromAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.webhook_lambda.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.lambda.execution_arn}/*/*"
}
