terraform {
  backend "s3" {
    # Replace with the state_bucket_name output from `terraform apply` in infra/bootstrap/.
    bucket  = "REPLACE_WITH_STATE_BUCKET_NAME"
    key     = "dev/terraform.tfstate"
    region  = "eu-central-1"
    encrypt = true
  }
}
