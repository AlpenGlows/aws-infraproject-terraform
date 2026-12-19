# cluster connection details and Karpenter outputs
data "terraform_remote_state" "eks" {
  backend = "s3"

  config = {
    bucket = "your-tfstate-bucket"
    key    = "4-eks/terraform.tfstate"
    region = "eu-central-1"
  }
}

# VPC ID for the LB Controller
# (pods cannot read it from IMDS because the hop limit is 1)
data "terraform_remote_state" "network" {
  backend = "s3"

  config = {
    bucket = "your-tfstate-bucket"
    key    = "1-network/terraform.tfstate"
    region = "eu-central-1"
  }
}

locals {
  eks     = data.terraform_remote_state.eks.outputs
  network = data.terraform_remote_state.network.outputs
}
