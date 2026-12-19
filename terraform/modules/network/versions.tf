# modules declare provider requirements only; the provider block lives in the root layer
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
