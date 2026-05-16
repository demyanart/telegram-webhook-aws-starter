.PHONY: bootstrap build-push deploy set-webhook logs logs-api tf-fmt tf-plan destroy

AWS_REGION ?= eu-central-1
TF_DIR     := infra/environments/dev
IMAGE_TAG  ?= latest

# Resolved from terraform outputs once the relevant resources exist.
ECR_URI         = $(shell cd $(TF_DIR) && terraform output -raw ecr_webhook_repository_url 2>/dev/null)
LAMBDA_FN       = $(shell cd $(TF_DIR) && terraform output -raw webhook_function_name 2>/dev/null)
WEBHOOK_URL     = $(shell cd $(TF_DIR) && terraform output -raw webhook_url 2>/dev/null)
SECRET_ARN      = $(shell cd $(TF_DIR) && terraform output -raw secret_arn 2>/dev/null)
API_LOG_GROUP   = $(shell cd $(TF_DIR) && terraform output -raw api_gw_log_group_name 2>/dev/null)

# ----------------------------------------------------------------------------
# bootstrap: first-time deploy. Solves the chicken-and-egg between Lambda and
# ECR by applying only the ECR repo, pushing the image, then applying the rest.
# Assumes you've already run `terraform apply` in infra/bootstrap/ and wired
# backend.tf to the resulting S3 bucket.
# ----------------------------------------------------------------------------
bootstrap: ## First-time deploy: apply ECR, push your image, then full apply.
	@test -f Dockerfile || { echo "ERROR: Dockerfile missing at repo root. Add one before bootstrapping."; exit 1; }
	cd $(TF_DIR) && terraform apply -target=module.webhook_lambda.aws_ecr_repository.webhook_lambda_image
	$(MAKE) build-push
	cd $(TF_DIR) && terraform apply

build-push: ## Build the Dockerfile and push :$(IMAGE_TAG) to ECR.
	docker build -f Dockerfile -t telegram-webhook-lambda:$(IMAGE_TAG) .
	aws ecr get-login-password --region $(AWS_REGION) | \
		docker login --username AWS --password-stdin $(ECR_URI)
	docker tag telegram-webhook-lambda:$(IMAGE_TAG) $(ECR_URI):$(IMAGE_TAG)
	docker push $(ECR_URI):$(IMAGE_TAG)

deploy: build-push ## Build, push, and update the Lambda function code.
	aws lambda update-function-code \
		--region $(AWS_REGION) \
		--function-name $(LAMBDA_FN) \
		--image-uri $(ECR_URI):$(IMAGE_TAG)
	aws lambda wait function-updated --region $(AWS_REGION) --function-name $(LAMBDA_FN)

# Reads tg_token + tg_webhook_secret from Secrets Manager so you don't have to
# pass them on the command line. Requires `jq` and IAM permission to GetSecretValue.
set-webhook: ## Register the webhook with Telegram using values from Secrets Manager.
	@SECRET_JSON=$$(aws secretsmanager get-secret-value --region $(AWS_REGION) --secret-id "$(SECRET_ARN)" --query SecretString --output text) && \
	 TG_TOKEN=$$(echo "$$SECRET_JSON" | jq -r .tg_token) && \
	 TG_WEBHOOK_SECRET=$$(echo "$$SECRET_JSON" | jq -r .tg_webhook_secret) && \
	 curl -sS -X POST "https://api.telegram.org/bot$$TG_TOKEN/setWebhook" \
		-H "Content-Type: application/json" \
		-d "{\"url\": \"$(WEBHOOK_URL)\", \"secret_token\": \"$$TG_WEBHOOK_SECRET\", \"allowed_updates\": [\"message\", \"callback_query\"]}" && echo

logs: ## Tail Lambda CloudWatch logs (last 5 minutes, follow).
	aws logs tail /aws/lambda/$(LAMBDA_FN) --region $(AWS_REGION) --since 5m --follow

logs-api: ## Tail API Gateway access logs (last 5 minutes, follow).
	aws logs tail $(API_LOG_GROUP) --region $(AWS_REGION) --since 5m --follow

tf-fmt: ## terraform fmt -recursive over infra/.
	terraform fmt -recursive infra/

tf-plan: ## terraform plan in the dev environment.
	cd $(TF_DIR) && terraform plan

destroy: ## Tear down everything in infra/environments/dev. Does not touch the bootstrap state bucket.
	cd $(TF_DIR) && terraform destroy
