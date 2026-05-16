variable "aws_region" {
  type    = string
  default = "eu-central-1"
}

variable "project_name" {
  type        = string
  default     = "telegram-webhook"
  description = "Used in the S3 state bucket name: tf-state-<project_name>-<account_id>."
}
