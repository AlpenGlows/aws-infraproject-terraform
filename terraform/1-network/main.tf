# VPC built from the local network module
module "network" {
  source = "../modules/network"

  name         = "alpenglow-demo"
  cluster_name = "alpenglow-demo-eks" # used for EKS / Karpenter subnet discovery tags
  vpc_cidr     = "10.0.0.0/16"
  azs          = ["eu-central-1a", "eu-central-1b"]

  public_subnet_cidrs  = ["10.0.0.0/24", "10.0.1.0/24"]
  private_subnet_cidrs = ["10.0.10.0/24", "10.0.11.0/24"]
  tags                 = var.tags
}
