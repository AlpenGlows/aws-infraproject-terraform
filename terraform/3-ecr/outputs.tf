# consumed by 2-jenkins to scope the ECR push policy
output "app_repository_arns" {
  value = [for repo in module.ecr_app : repo.repository_arn]
}

output "chart_repository_arn" {
  value = module.ecr_chart.repository_arn
}
