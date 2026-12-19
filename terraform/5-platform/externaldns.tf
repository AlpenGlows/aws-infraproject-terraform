# ExternalDNS: writes Route 53 records for Ingress hostnames
resource "helm_release" "external_dns" {
  name       = "external-dns"
  namespace  = "kube-system"
  repository = "https://kubernetes-sigs.github.io/external-dns/"
  chart      = "external-dns"
  version    = "1.24.0"

  wait = true

  values = [yamlencode({
    provider = {
      name = "aws"
    }

    # the pod cannot discover its region on its own
    env = [{
      name  = "AWS_DEFAULT_REGION"
      value = var.aws_region
    }]

    # watch Ingresses only
    sources = ["ingress"]

    domainFilters = [var.hosted_zone_name]

    # delete the record when the Ingress is deleted
    policy = "sync"

    # TXT ownership records: only touch records this cluster created
    registry   = "txt"
    txtOwnerId = local.eks.cluster_name

    # pin to a single zone ID in case another zone has the same name
    extraArgs = ["--zone-id-filter=${data.aws_route53_zone.main.zone_id}"]

    # must match the pod identity association
    serviceAccount = {
      create = true
      name   = "external-dns"
    }

    nodeSelector = {
      "karpenter.sh/controller" = "true"
    }
    tolerations = [{
      key      = "CriticalAddonsOnly"
      operator = "Exists"
    }]
  })]

  # the LB Controller webhook validates new Services, so it must be ready first
  depends_on = [module.external_dns_pod_identity, helm_release.lb_controller]
}
