variable "aws_region" {
  description = "Region where resources are created"
  type        = string
  default     = "eu-central-1"
}

variable "cluster_name" {
  description = "EKS cluster name. Must match cluster_name in 1-network (used in subnet tags)"
  type        = string
  default     = "alpenglow-demo-eks"
}
