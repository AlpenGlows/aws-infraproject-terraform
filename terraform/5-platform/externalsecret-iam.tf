# IAM side of External Secrets Operator (role + pod identity)

# chart repository created in 3-ecr (read-only lookup)
data "aws_ecr_repository" "chart" {
  name = "alpenglow-charts/voting-app"
}

# account ID for SSM parameter ARNs
data "aws_caller_identity" "current" {}

module "external_secrets_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "2.11.0"

  name            = "alpenglow-external-secrets"
  use_name_prefix = false

  attach_custom_policy = true
  policy_statements = [
    {
      # ECR auth token: AWS only supports "*" for this action
      sid       = "EcrToken"
      actions   = ["ecr:GetAuthorizationToken"]
      resources = ["*"]
    },
    {
      # pull access to our chart repository only
      sid = "EcrPullChart"
      actions = [
        "ecr:BatchGetImage",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchCheckLayerAvailability",
        # lets ArgoCD list tags to resolve "1.0.*" to the newest chart
        "ecr:ListImages",
      ]
      resources = [data.aws_ecr_repository.chart.arn]
    },
    {
      # ArgoCD's GitLab deploy token: /alpenglow/argocd/* only
      sid     = "SsmReadArgocdGitlab"
      actions = ["ssm:GetParameter"]
      resources = [
        "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/alpenglow/argocd/*"
      ]
    },
    {
      # Grafana admin password: /alpenglow/monitoring/* only
      sid     = "SsmReadMonitoring"
      actions = ["ssm:GetParameter"]
      resources = [
        "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/alpenglow/monitoring/*"
      ]
    }
  ]

  # must match the service account name in the Helm release
  associations = {
    this = {
      cluster_name    = local.eks.cluster_name
      namespace       = "external-secrets"
      service_account = "external-secrets"
    }
  }

  tags = {
    Project = "alpenglow"
  }
}
