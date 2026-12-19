# ArgoCD: deploys the Helm charts published to ECR.
# Not exposed publicly; access it with:
#   kubectl port-forward svc/argocd-server -n argocd 8080:443
resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "10.20.0" # ArgoCD v3.6.3

  wait = true

  values = [yamlencode({
    # stable resource names (service: argocd-server)
    fullnameOverride = "argocd"

    # all ArgoCD pods run on the system nodes
    global = {
      nodeSelector = {
        "karpenter.sh/controller" = "true"
      }
      tolerations = [{
        key      = "CriticalAddonsOnly"
        operator = "Exists"
      }]
    }

    # not needed for the demo; saves resources on small system nodes
    dex = {
      enabled = false
    }
    notifications = {
      enabled = false
    }
  })]
}
