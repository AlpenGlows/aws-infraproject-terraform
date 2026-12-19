# External Secrets Operator: syncs secrets / tokens from AWS into Kubernetes Secrets
# and refreshes them before they expire
resource "helm_release" "external_secrets" {
  name             = "external-secrets"
  namespace        = "external-secrets"
  create_namespace = true
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  version          = "2.15.0"

  wait = true

  values = [yamlencode({
    # must match the pod identity association
    serviceAccount = {
      create = true
      name   = "external-secrets"
    }

    # controller, webhook and cert-controller all run on system nodes
    global = {
      nodeSelector = {
        "karpenter.sh/controller" = "true"
      }
      tolerations = [{
        key      = "CriticalAddonsOnly"
        operator = "Exists"
      }]
    }
  })]

  # the LB Controller webhook validates new Services, so it must be ready first
  depends_on = [module.external_secrets_pod_identity, helm_release.lb_controller]
}
