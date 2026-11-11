resource "random_password" "grafana_admin" {
  length           = 32
  special          = true
  override_special = "_-"
}

resource "helm_release" "monitoring" {
  name             = "kube-prometheus-stack"
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = var.kube_prometheus_stack_chart_version
  namespace        = "monitoring"
  create_namespace = true

  values = [yamlencode({
    # EKS manages these control-plane components outside the worker nodes, so
    # the chart's in-cluster endpoints are not available to Prometheus.
    kubeControllerManager = { enabled = false }
    kubeEtcd              = { enabled = false }
    kubeScheduler         = { enabled = false }
    kubeProxy             = { enabled = false }

    alertmanager = {
      alertmanagerSpec = {
        storage = {
          volumeClaimTemplate = {
            spec = {
              storageClassName = "gp3"
              accessModes      = ["ReadWriteOnce"]
              resources        = { requests = { storage = "2Gi" } }
            }
          }
        }
      }
    }

    grafana = {
      adminPassword = random_password.grafana_admin.result
      persistence = {
        enabled          = true
        type             = "pvc"
        storageClassName = "gp3"
        accessModes      = ["ReadWriteOnce"]
        size             = "5Gi"
      }
      service = { type = "ClusterIP" }
    }

    prometheus = {
      prometheusSpec = {
        retention     = "7d"
        retentionSize = "20GB"
        storageSpec = {
          volumeClaimTemplate = {
            spec = {
              storageClassName = "gp3"
              accessModes      = ["ReadWriteOnce"]
              resources        = { requests = { storage = "30Gi" } }
            }
          }
        }
      }
    }
  })]

  wait            = true
  timeout         = 900
  atomic          = true
  cleanup_on_fail = true
}
