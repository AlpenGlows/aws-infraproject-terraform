# 1) Karpenter controller (IAM, SQS and pod identity were created in 4-eks)
resource "helm_release" "karpenter" {
  name       = "karpenter"
  namespace  = "kube-system"
  repository = "oci://public.ecr.aws/karpenter"
  chart      = "karpenter"
  version    = var.karpenter_version

  wait = true

  values = [yamlencode({
    settings = {
      clusterName       = local.eks.cluster_name
      interruptionQueue = local.eks.karpenter_queue_name
    }

    # never run Karpenter on a node it manages itself
    nodeSelector = {
      "karpenter.sh/controller" = "true"
    }
    tolerations = [{
      key      = "CriticalAddonsOnly"
      operator = "Exists"
    }]

    # do not depend on CoreDNS; use the VPC resolver directly
    dnsPolicy = "Default"
  })]
}

# 2) EC2NodeClass + NodePool, packaged as a small local chart.
# Their CRDs only exist after Karpenter is installed; Helm does not validate
# types at plan time, so both can be applied in a single run.
resource "helm_release" "karpenter_config" {
  name      = "karpenter-config"
  namespace = "kube-system"
  chart     = "${path.module}/charts/karpenter-config"

  values = [yamlencode({
    clusterName  = local.eks.cluster_name
    nodeRoleName = local.eks.karpenter_node_iam_role_name
  })]

  # on destroy this is removed first, while Karpenter can still terminate its nodes
  depends_on = [helm_release.karpenter]
}
