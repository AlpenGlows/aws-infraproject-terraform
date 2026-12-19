# one ECR repository per application image
locals {
  app_images = ["vote", "result", "worker"]
}

module "ecr_app" {
  source  = "terraform-aws-modules/ecr/aws"
  version = "3.2.1"

  for_each = toset(local.app_images)

  repository_name = "alpenglow-voting-app/${each.key}"
  repository_type = "private"

  # a tag (= Jenkins build number) can never be overwritten
  repository_image_tag_mutability = "IMMUTABLE"
  repository_image_scan_on_push   = true

  # demo only: allow destroying non-empty repositories during the daily teardown
  repository_force_delete = true

  repository_lifecycle_policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = {
        type = "expire"
      }
    }]
  })

  tags = {
    Project = "alpenglow"
  }
}

# Helm chart repository (OCI)
# helm push ... oci://<registry>/alpenglow-charts → repository: alpenglow-charts/<chart name>
module "ecr_chart" {
  source  = "terraform-aws-modules/ecr/aws"
  version = "3.2.1"

  repository_name = "alpenglow-charts/voting-app"
  repository_type = "private"

  repository_image_tag_mutability = "IMMUTABLE"

  # vulnerability scanning is meaningless for Helm charts
  repository_image_scan_on_push = false

  # demo only
  repository_force_delete = true

  repository_lifecycle_policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the last 10 charts"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = {
        type = "expire"
      }
    }]
  })

  tags = {
    Project = "alpenglow"
  }
}
