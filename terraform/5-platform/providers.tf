provider "aws" {
  region = var.aws_region
}

# Helm connects to the cluster the same way kubectl does
provider "helm" {
  kubernetes = {
    host                   = local.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(local.eks.cluster_certificate_authority_data)

    # short-lived token from the AWS CLI on every connection (current AWS_PROFILE identity)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", local.eks.cluster_name, "--region", var.aws_region]
    }
  }
}
