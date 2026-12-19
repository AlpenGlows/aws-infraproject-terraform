module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.30.2"

  name               = var.cluster_name
  kubernetes_version = "1.36"

  # public endpoint for kubectl from a workstation, private endpoint for nodes
  endpoint_public_access  = true
  endpoint_private_access = true

  # the identity running terraform apply becomes cluster admin
  enable_cluster_creator_admin_permissions = true

  vpc_id     = data.terraform_remote_state.network.outputs.vpc_id
  subnet_ids = data.terraform_remote_state.network.outputs.private_subnet_ids

  addons = {
    # pod networking (nodes stay NotReady without it)
    vpc-cni = {
      before_compute = true
      # enforce Kubernetes NetworkPolicies (disabled by default)
      configuration_values = jsonencode({
        enableNetworkPolicy = "true"
      })
    }
    # IAM for pods; Karpenter, ESO, ExternalDNS and LB Controller rely on it
    eks-pod-identity-agent = {
      before_compute = true
    }
    kube-proxy = {}
    coredns    = {}

    # persistent volumes (postgres, redis, Prometheus) on EBS
    aws-ebs-csi-driver = {
      pod_identity_association = [{
        role_arn        = module.ebs_csi_pod_identity.iam_role_arn
        service_account = "ebs-csi-controller-sa"
      }]
      configuration_values = jsonencode({
        # default gp3 StorageClass, so PVCs do not need a class name
        defaultStorageClass = {
          enabled = true
        }
        controller = {
          # run on system nodes so it never keeps a Karpenter node alive
          nodeSelector = {
            "karpenter.sh/controller" = "true"
          }
          # tag created volumes; the teardown script checks for leftovers with this tag
          extraVolumeTags = {
            Project = "alpenglow"
          }
        }
      })
    }
  }

  # two fixed system nodes for controllers (Karpenter, CoreDNS, ArgoCD, ...)
  eks_managed_node_groups = {
    system = {
      instance_types = ["t3.medium"]

      min_size     = 2
      max_size     = 3
      desired_size = 2

      labels = {
        "karpenter.sh/controller" = "true"
      }

      # keep application pods off the system nodes; they go to Karpenter nodes
      taints = {
        addons_only = {
          key    = "CriticalAddonsOnly"
          value  = "true"
          effect = "NO_SCHEDULE"
        }
      }
    }
  }

  # Karpenter finds the node security group by this tag (subnets carry the same tag)
  node_security_group_tags = {
    "karpenter.sh/discovery" = var.cluster_name
  }

  tags = {
    Project = "alpenglow"
  }
}
