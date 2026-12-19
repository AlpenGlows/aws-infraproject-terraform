# AWS Load Balancer Controller: IAM role + pod identity
module "lb_controller_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "2.11.0"

  # prefixed to avoid collisions in a shared account
  name            = "alpenglow-lb-controller"
  use_name_prefix = false

  attach_aws_lb_controller_policy = true
  aws_lb_controller_policy_name   = "alpenglow-lb-controller"

  associations = {
    this = {
      cluster_name    = local.eks.cluster_name
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
    }
  }

  tags = {
    Project = "alpenglow"
  }
}

# the controller itself: turns Ingress objects into ALBs
resource "helm_release" "lb_controller" {
  name       = "aws-load-balancer-controller"
  namespace  = "kube-system"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "3.6.3"

  wait = true

  values = [yamlencode({
    clusterName = local.eks.cluster_name
    region      = var.aws_region

    # passed explicitly: the pod cannot reach IMDS to discover it
    vpcId = local.network.vpc_id

    # must match the pod identity association above
    serviceAccount = {
      create = true
      name   = "aws-load-balancer-controller"
    }

    nodeSelector = {
      "karpenter.sh/controller" = "true"
    }
    tolerations = [{
      key      = "CriticalAddonsOnly"
      operator = "Exists"
    }]
  })]

  depends_on = [module.lb_controller_pod_identity]
}
