# lets ArgoCD read the application repo (Application manifests):
# deploy token in SSM (created manually) → ESO → ArgoCD repository Secret.
# Also creates the root "app-of-apps" Application.
resource "helm_release" "argocd_gitlab" {
  name      = "argocd-gitlab"
  namespace = "argocd"
  chart     = "${path.module}/charts/argocd-gitlab"

  values = [yamlencode({
    region  = var.aws_region
    repoUrl = var.gitlab_repo_url
  })]

  depends_on = [helm_release.external_secrets, helm_release.argocd, module.external_secrets_pod_identity]
}
