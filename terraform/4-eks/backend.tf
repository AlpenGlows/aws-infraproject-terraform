terraform {
  backend "s3" {
    bucket = "your-tfstate-bucket"

    key = "4-eks/terraform.tfstate"

    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
