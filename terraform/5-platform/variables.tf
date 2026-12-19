variable "aws_region" {
  description = "Region where resources are created"
  type        = string
  default     = "eu-central-1"
}

variable "karpenter_version" {
  description = "Karpenter Helm chart version"
  type        = string
  default     = "1.14.4"
}

variable "hosted_zone_name" {
  description = "Existing public Route 53 hosted zone (may be shared: only alpenglow-* records are touched)"
  type        = string
  default     = "example.com"
}

variable "app_domain" {
  description = "Public hostname of the application. Must start with alpenglow- (see externaldns-iam.tf)"
  type        = string
  default     = "alpenglow-voting.example.com"
}

variable "gitlab_repo_url" {
  description = "Application repository; ArgoCD reads the Application manifests from it"
  type        = string
  default     = "https://gitlab.com/your-group/example-voting-app.git"
}
