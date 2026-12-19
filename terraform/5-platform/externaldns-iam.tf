# IAM side of ExternalDNS (role + pod identity)

# Guardrail for a shared hosted zone: explicitly deny changes to any record
# that is not ours, even if the ExternalDNS configuration is wrong
data "aws_iam_policy_document" "external_dns_only_ours" {
  statement {
    sid       = "OnlyAlpenglowRecords"
    effect    = "Deny"
    actions   = ["route53:ChangeResourceRecordSets"]
    resources = [data.aws_route53_zone.main.arn]

    condition {
      test     = "ForAnyValue:StringNotLike"
      variable = "route53:ChangeResourceRecordSetsNormalizedRecordNames"
      values = [
        "alpenglow-*.${var.hosted_zone_name}",   # main record: alpenglow-voting.example.com
        "*-alpenglow-*.${var.hosted_zone_name}", # ownership TXT record: a-alpenglow-voting.example.com
        "*.alpenglow-*.${var.hosted_zone_name}", # subdomains: result.alpenglow-voting.example.com (+ its TXT)
      ]
    }
  }
}

module "external_dns_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "2.11.0"

  name            = "alpenglow-external-dns"
  use_name_prefix = false

  # module-provided policy, scoped to this zone only
  attach_external_dns_policy    = true
  external_dns_policy_name      = "alpenglow-external-dns"
  external_dns_hosted_zone_arns = [data.aws_route53_zone.main.arn]

  # add the deny guardrail on top
  override_policy_documents = [data.aws_iam_policy_document.external_dns_only_ours.json]

  associations = {
    this = {
      cluster_name    = local.eks.cluster_name
      namespace       = "kube-system"
      service_account = "external-dns"
    }
  }

  tags = {
    Project = "alpenglow"
  }
}
