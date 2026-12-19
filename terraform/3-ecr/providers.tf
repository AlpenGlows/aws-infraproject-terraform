# credentials come from the AWS CLI profile / SSO session, never from code
provider "aws" {
  region = var.aws_region
}
