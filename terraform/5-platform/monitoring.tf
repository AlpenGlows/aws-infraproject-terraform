# Grafana admin password: SSM (created manually) → ESO → Secret in the monitoring namespace
resource "helm_release" "monitoring_secrets" {
  name             = "monitoring-secrets"
  namespace        = "monitoring"
  create_namespace = true
  chart            = "${path.module}/charts/monitoring-secrets"

  values = [yamlencode({
    region = var.aws_region
  })]

  depends_on = [helm_release.external_secrets, module.external_secrets_pod_identity]
}

# Prometheus + Grafana + Alertmanager + node-exporter + kube-state-metrics
resource "helm_release" "kube_prometheus_stack" {
  name       = "kube-prometheus-stack"
  namespace  = "monitoring"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = "94.5.0"

  # large CRDs: the first install takes a while
  wait    = true
  timeout = 900

  values = [yamlencode({
    # the EKS control plane is managed by AWS; these targets are unreachable
    kubeControllerManager = { enabled = false }
    kubeScheduler         = { enabled = false }
    kubeEtcd              = { enabled = false }
    kubeProxy             = { enabled = false }

    prometheusOperator = {
      nodeSelector = {
        "karpenter.sh/controller" = "true"
      }
      tolerations = [{
        key      = "CriticalAddonsOnly"
        operator = "Exists"
      }]
    }

    "kube-state-metrics" = {
      nodeSelector = {
        "karpenter.sh/controller" = "true"
      }
      tolerations = [{
        key      = "CriticalAddonsOnly"
        operator = "Exists"
      }]
    }

    # node-exporter must run on every node, including tainted system nodes
    "prometheus-node-exporter" = {
      tolerations = [{
        operator = "Exists"
      }]
    }

    prometheus = {
      prometheusSpec = {
        retention     = "7d"
        retentionSize = "8GB"

        # pick up our own ServiceMonitors / PodMonitors / rules as well
        serviceMonitorSelectorNilUsesHelmValues = false
        podMonitorSelectorNilUsesHelmValues     = false
        ruleSelectorNilUsesHelmValues           = false

        # delete the EBS volume on uninstall so nothing is left behind
        persistentVolumeClaimRetentionPolicy = {
          whenDeleted = "Delete"
          whenScaled  = "Retain"
        }

        resources = {
          requests = { cpu = "200m", memory = "1Gi" }
          limits   = { memory = "2Gi" }
        }

        # persistent storage on the default gp3 StorageClass
        storageSpec = {
          volumeClaimTemplate = {
            spec = {
              accessModes = ["ReadWriteOnce"]
              resources   = { requests = { storage = "10Gi" } }
            }
          }
        }
      }
    }

    alertmanager = {
      alertmanagerSpec = {
        persistentVolumeClaimRetentionPolicy = {
          whenDeleted = "Delete"
          whenScaled  = "Retain"
        }
        storage = {
          volumeClaimTemplate = {
            spec = {
              accessModes = ["ReadWriteOnce"]
              resources   = { requests = { storage = "2Gi" } }
            }
          }
        }
      }
    }

    grafana = {
      # credentials from the Secret written by ESO
      admin = {
        existingSecret = "grafana-admin"
        userKey        = "admin-user"
        passwordKey    = "admin-password"
      }
      persistence = {
        enabled = true
        size    = "5Gi"
      }
      # RWO volume: stop the old pod before starting the new one
      deploymentStrategy = {
        type = "Recreate"
      }
    }
  })]

  # Grafana does not start without its admin Secret
  depends_on = [helm_release.monitoring_secrets]
}
