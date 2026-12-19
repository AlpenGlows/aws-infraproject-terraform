# VPC and private subnets from the network layer
data "terraform_remote_state" "network" {
  backend = "s3"

  config = {
    bucket = "your-tfstate-bucket"
    key    = "1-network/terraform.tfstate"
    region = "eu-central-1"
  }
}
