# read-only access to other layers' outputs stored in S3
data "terraform_remote_state" "network" {
  backend = "s3"

  config = {
    bucket = "your-tfstate-bucket"
    key    = "1-network/terraform.tfstate"
    region = "eu-central-1"
  }
}

# ECR repository ARNs, so Jenkins gets push access to exactly these repos
data "terraform_remote_state" "ecr" {
  backend = "s3"

  config = {
    bucket = "your-tfstate-bucket"
    key    = "3-ecr/terraform.tfstate"
    region = "eu-central-1"
  }
}

# latest Amazon Linux 2023 AMI
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# current account ID, used to build SSM parameter ARNs.
# Note: data "aws_ssm_parameter" is deliberately NOT used for the GitLab token,
# because it would copy the secret value into Terraform state.
data "aws_caller_identity" "current" {}
