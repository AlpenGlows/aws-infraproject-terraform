# IAM side of the EBS CSI driver, bound to the driver's service account via EKS Pod Identity.
# The add-on itself is installed in main.tf → addons → aws-ebs-csi-driver
module "ebs_csi_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "2.11.0"

  # shared AWS account: every IAM name is prefixed with alpenglow-
  name            = "alpenglow-ebs-csi"
  use_name_prefix = false

  # module-provided policy (create / attach / delete volumes);
  # delete is limited to volumes tagged by the driver (ebs.csi.aws.com/cluster)
  attach_aws_ebs_csi_policy = true
  aws_ebs_csi_policy_name   = "alpenglow-ebs-csi"

  # the association is created by the add-on, not here

  tags = {
    Project = "alpenglow"
  }
}
