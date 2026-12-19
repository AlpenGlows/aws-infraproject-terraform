# look up the existing public hosted zone (read-only)
data "aws_route53_zone" "main" {
  name         = var.hosted_zone_name
  private_zone = false
}

# TLS certificate for the app; the AWS LB Controller attaches it to the ALB
module "acm" {
  source  = "terraform-aws-modules/acm/aws"
  version = "6.3.1"

  domain_name = var.app_domain
  # second hostname for the result UI
  subject_alternative_names = ["result.${var.app_domain}"]
  zone_id                   = data.aws_route53_zone.main.zone_id

  validation_method   = "DNS"
  wait_for_validation = true

  # shared zone: never overwrite an existing record with the same name
  validation_allow_overwrite_records = false

  tags = {
    Name    = "alpenglow-voting"
    Project = "alpenglow"
  }
}
