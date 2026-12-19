# consumed by 5-platform through terraform_remote_state

# Helm provider connection + Karpenter settings
output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "cluster_certificate_authority_data" {
  value = module.eks.cluster_certificate_authority_data
}

# SQS queue Karpenter reads spot / maintenance interruption events from
output "karpenter_queue_name" {
  value = module.karpenter.queue_name
}

# IAM role the EC2NodeClass attaches to Karpenter nodes
output "karpenter_node_iam_role_name" {
  value = module.karpenter.node_iam_role_name
}
