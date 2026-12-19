terraform {
  backend "s3" {
    bucket = "your-tfstate-bucket"

    # each layer keeps its state under its own key
    key = "1-network/terraform.tfstate"

    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true # native S3 state locking, no DynamoDB table needed
  }
}
