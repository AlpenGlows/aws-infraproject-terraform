# lets ArgoCD pull Helm charts from private ECR:
# ESO generates an ECR token → writes an ArgoCD repository Secret → refreshes it hourly
resource "helm_release" "argocd_ecr" {
  name      = "argocd-ecr"
  namespace = "argocd"
  chart     = "${path.module}/charts/argocd-ecr"

  values = [yamlencode({
    region = var.aws_region
    # ".../alpenglow-charts/voting-app" → ".../alpenglow-charts"
    repoUrl = trimsuffix(data.aws_ecr_repository.chart.repository_url, "/voting-app")
  })]

  depends_on = [helm_release.external_secrets, helm_release.argocd]
}
