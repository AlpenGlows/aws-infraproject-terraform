variable "aws_region" {
  description = "Region where resources are created"
  type        = string
  default     = "eu-central-1"
}

variable "app_repo_url" {
  description = "Git URL of the application repository (contains the Jenkinsfile and Helm chart)"
  type        = string
  default     = "https://gitlab.com/your-group/example-voting-app.git"
}
