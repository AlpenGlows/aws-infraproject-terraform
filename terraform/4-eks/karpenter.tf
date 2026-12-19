# AWS side of Karpenter: IAM roles, SQS interruption queue, EventBridge rules.
# The Karpenter controller itself (Helm) is installed in 5-platform.
module "karpenter" {
  source  = "terraform-aws-modules/eks/aws//modules/karpenter"
  version = "21.30.2"

  cluster_name = module.eks.cluster_name

  # controller role (launch / terminate EC2)
  iam_role_name              = "alpenglow-karpenter-controller"
  iam_role_use_name_prefix   = false
  iam_policy_name            = "alpenglow-karpenter-controller"
  iam_policy_use_name_prefix = false

  # the policy exceeds the 6144-char managed policy limit → inline policy (limit 10240)
  enable_inline_policy = true

  # role attached to nodes launched by Karpenter;
  # fixed name because the EC2NodeClass in 5-platform references it
  node_iam_role_name            = "alpenglow-karpenter-node"
  node_iam_role_use_name_prefix = false

  # EventBridge rule names are limited to 64 chars: prefix + rule + 26 random chars
  rule_name_prefix = "alpenglow-karp-"

  create_pod_identity_association = true

  tags = {
    Project = "alpenglow"
  }
}
