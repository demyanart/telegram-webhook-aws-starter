# telegram-webhook-aws-starter

A minimal Terraform + Makefile starter for running a **Telegram bot on AWS Lambda** behind an API Gateway HTTP webhook, with config stored in Secrets Manager and a container-image-based deployment loop.

**No application code or runtime is included.** Bring your own `Dockerfile` and bot logic in any language Lambda can run as a container image (Python, Node.js, Go, Ruby, Java, .NET, or a custom runtime). This repository is the infrastructure scaffold, not the bot.

## What it provisions

- **API Gateway HTTP API** with a `POST /tg-webhook` route
- **Lambda function** (container image, ARM64, 256 MB, 15 s timeout)
- **ECR repository** for the Lambda image
- **Secrets Manager secret** seeded with `{ tg_token, tg_webhook_secret }`, then ignored by Terraform — rotate values in the AWS console without producing plan drift
- **IAM role + policy** for Lambda execution and `secretsmanager:GetSecretValue`
- **CloudWatch log groups** for Lambda and API Gateway (30-day retention)

Terraform state lives in S3, provisioned by a one-shot bootstrap stack in `infra/bootstrap/`.

```
infra/
  bootstrap/                 # one-time, local state, creates the S3 state bucket
  modules/webhook-lambda/    # the reusable module
  environments/dev/          # one environment, references the module via S3 backend
Dockerfile                   # you provide
Makefile
```

## Prerequisites

- An AWS account with credentials configured locally (`aws sts get-caller-identity` should succeed)
- Terraform >= 1.2
- Docker
- `jq` and `curl` (used by `make set-webhook`)
- A Telegram bot token from [@BotFather](https://t.me/BotFather)
- **Your own `Dockerfile` at the repo root.** It must produce a Lambda-compatible container image (see [AWS docs](https://docs.aws.amazon.com/lambda/latest/dg/images-create.html)). A minimal Python example:
  ```dockerfile
  FROM public.ecr.aws/lambda/python:3.12
  COPY handler.py ${LAMBDA_TASK_ROOT}/
  CMD ["handler.lambda_handler"]
  ```
  Other base images: `public.ecr.aws/lambda/nodejs:20`, `public.ecr.aws/lambda/go:1`, `public.ecr.aws/lambda/ruby:3.3`, `public.ecr.aws/lambda/java:21`, `public.ecr.aws/lambda/dotnet:8`, or `public.ecr.aws/lambda/provided:al2023` for a custom runtime.

## First-time setup

### 1. Create the S3 state bucket (one-time per AWS account)

```sh
cd infra/bootstrap
terraform init
terraform apply
```

Note the `state_bucket_name` output.

### 2. Wire the dev environment to that bucket

Edit `infra/environments/dev/backend.tf` and replace `REPLACE_WITH_STATE_BUCKET_NAME` with the bucket from step 1.

### 3. Configure variables

```sh
cd infra/environments/dev
cp terraform.tfvars.example terraform.tfvars
```

Fill in:
- `tg_token` — your bot token from BotFather
- `tg_webhook_secret` — opaque string Telegram echoes back on every webhook call. Generate with `openssl rand -hex 32`. Allowed characters: `A-Z a-z 0-9 _ -` (Telegram rejects `+` and `/`).

Override defaults if you need different resource names.

### 4. Add your `Dockerfile` at the repo root

The Makefile builds whatever's at `./Dockerfile` — see Prerequisites for examples.

### 5. Bootstrap

```sh
terraform init               # in infra/environments/dev, picks up the S3 backend
cd ../../..                  # back to repo root
make bootstrap
```

`make bootstrap` does the chicken-and-egg dance: applies only the ECR repository, builds and pushes your image, then applies the rest (Lambda + API Gateway + Secrets Manager + IAM + CloudWatch).

### 6. Register the webhook with Telegram

```sh
make set-webhook
```

This pulls the webhook URL from `terraform output`, reads the bot token and secret from Secrets Manager, and calls Telegram's `setWebhook`. Your bot is live.

## Subsequent deploys

```sh
make deploy
```

Rebuilds the `Dockerfile`, pushes a new image, and updates the Lambda function code. No Terraform involved.

## Configuration via Secrets Manager

Your Lambda receives one environment variable: `APP_CONFIG_SECRET_ARN`. Call `secretsmanager:GetSecretValue` once at cold start to load the JSON `{ tg_token, tg_webhook_secret }`. The handler should verify Telegram's `X-Telegram-Bot-Api-Secret-Token` header against `tg_webhook_secret` and reject unmatched requests with HTTP 401.

To add more keys (database URLs, API keys, feature flags), edit the JSON directly in the AWS console — Terraform ignores future changes (`lifecycle.ignore_changes = [secret_string]`), so rotations don't show up in `terraform plan`. The IAM policy is scoped to this specific secret, so reads work out of the box.

The secret name is `<webhook_lambda_name>/config` (default: `telegram-bot-webhook/config`).

## Other Makefile targets

| Command | Description |
|---------|-------------|
| `make logs` | Tail Lambda CloudWatch logs (last 5 min, follow). |
| `make logs-api` | Tail API Gateway access logs. |
| `make tf-fmt` | `terraform fmt -recursive infra/`. |
| `make tf-plan` | `terraform plan` in `infra/environments/dev`. |
| `make destroy` | Tear down everything in `infra/environments/dev`. Does not touch the bootstrap state bucket. |

## Tearing it all down

```sh
cd infra/environments/dev && terraform destroy
cd ../../bootstrap         && terraform destroy
```

The state bucket has versioning enabled and a public-access block, so empty it before destroying if `terraform destroy` complains.

## Customization

Most knobs live in `infra/modules/webhook-lambda/variables.tf`:

- `lambda_memory_size` (default 256 MB)
- `lambda_timeout` (default 15 s — Telegram expects a webhook response within ~10 s, so don't push this past 15)
- `lambda_architecture` (default `arm64`; switch to `x86_64` if your image isn't multi-arch)
- `log_retention_days` (default 30)
- `route_key` (default `POST /tg-webhook`)
- `api_gw_name`, `iam_role_name` — override these if you deploy multiple instances of the module in the same account

The `webhook-lambda` module is also reusable as-is for a second environment (e.g. `infra/environments/staging/`) — copy the dev folder, change the backend state key, override resource names so they don't collide.

## Adding a worker Lambda (e.g. for long-running work)

Telegram's webhook expects a response within ~10 seconds. If your bot needs to do work that takes longer (LLM calls, heavy queries), have the webhook Lambda enqueue the work (SQS, Step Functions, or direct async invoke of a second Lambda) and respond immediately.

The module's `iam_role_arn` and `secret_arn` outputs are designed to be reused by sibling Lambdas in the same environment so they share config and secret access without duplication.

## License

MIT — see [LICENSE](./LICENSE).
