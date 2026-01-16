# infrastructure/terraform/modules/helm-addons/argocd.tf

# =============================================================================
# ARGOCD - GitOps Continuous Delivery
# =============================================================================
#
# Why Terraform (not self-managed):
#   - ArgoCD is the deployer - it can't deploy itself
#   - Must exist before any GitOps workflow works
#   - Bootstrap component, rarely changes
#
# What ArgoCD manages after bootstrap:
#   - Monitoring stack (Prometheus, Grafana, Loki)
#   - Ingress NGINX
#   - cert-manager
#   - MLflow
#   - Fraud detection serving (staging/prod)

resource "helm_release" "argocd" {
  count = var.enable_argocd ? 1 : 0

  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
#  version    = "5.51.6"
  namespace  = "argocd"

  create_namespace = true
  wait             = true
  timeout          = 600

  depends_on = [
    kubernetes_storage_class.gp3,
    helm_release.kyverno,
    helm_release.external_secrets,
    time_sleep.wait_for_cluster
  ]

  values = [
    yamlencode({
      # =======================================================================
      # GLOBAL SETTINGS
      # =======================================================================
      global = {
        image = {
          tag = "v2.9.3"
        }
      }

      # =======================================================================
      # CONTROLLER - Reconciles Application CRDs
      # =======================================================================
      controller = {
        replicas = var.environment == "prod" ? 2 : 1

        resources = {
          requests = {
            cpu    = "250m"
            memory = "256Mi"
          }
          limits = {
            memory = "512Mi"
          }
        }

        metrics = {
          enabled = true
          serviceMonitor = {
            enabled = var.enable_prometheus
            additionalLabels = {
              release = "kube-prometheus-stack"
            }
          }
        }
      }

      # =======================================================================
      # SERVER - API and UI
      # =======================================================================
      server = {
        replicas = var.environment == "prod" ? 2 : 1

        # Run in insecure mode - TLS terminated at ingress/LB
        extraArgs = [
          "--insecure"
        ]

        resources = {
          requests = {
            cpu    = "100m"
            memory = "128Mi"
          }
          limits = {
            memory = "256Mi"
          }
        }

        service = {
          type = "ClusterIP"
        }

        metrics = {
          enabled = true
          serviceMonitor = {
            enabled = var.enable_prometheus
            additionalLabels = {
              release = "kube-prometheus-stack"
            }
          }
        }
      }

      # =======================================================================
      # REPO SERVER - Clones repos, generates manifests
      # =======================================================================
      repoServer = {
        replicas = var.environment == "prod" ? 2 : 1

        resources = {
          requests = {
            cpu    = "100m"
            memory = "128Mi"
          }
          limits = {
            memory = "512Mi"
          }
        }

        metrics = {
          enabled = true
          serviceMonitor = {
            enabled = var.enable_prometheus
            additionalLabels = {
              release = "kube-prometheus-stack"
            }
          }
        }
      }

      # =======================================================================
      # APPLICATION SET CONTROLLER - Generates Applications from templates
      # =======================================================================
      applicationSet = {
        enabled  = true
        replicas = 1

        resources = {
          requests = {
            cpu    = "100m"
            memory = "128Mi"
          }
          limits = {
            memory = "256Mi"
          }
        }
      }

      # =======================================================================
      # REDIS - Caching layer
      # =======================================================================
      redis = {
        enabled = true

        resources = {
          requests = {
            cpu    = "100m"
            memory = "64Mi"
          }
          limits = {
            memory = "128Mi"
          }
        }
      }

      # =======================================================================
      # NOTIFICATIONS - Slack/email alerts (production)
      # =======================================================================
      notifications = {
        enabled = var.environment == "prod"

        resources = {
          requests = {
            cpu    = "100m"
            memory = "64Mi"
          }
          limits = {
            memory = "128Mi"
          }
        }
      }

      # =======================================================================
      # CONFIGS
      # =======================================================================
      configs = {
        # Known hosts for SSH (if using private repos)
        ssh = {
          knownHosts = ""
        }

        # Repository credentials (configured via ExternalSecret below)
        repositories = {}

        # Resource tracking method
        params = {
          "server.insecure"                       = true
          "application.namespaces"                = "argocd,staging,prod,mlflow,monitoring"
          "controller.diff.server.side"           = true
          "controller.self.heal.timeout.seconds"  = 5
        }

        # RBAC configuration
        rbac = {
          "policy.default" = "role:readonly"
          "policy.csv"     = <<-EOT
            # Admin role - full access
            p, role:admin, applications, *, */*, allow
            p, role:admin, clusters, *, *, allow
            p, role:admin, repositories, *, *, allow
            p, role:admin, projects, *, *, allow
            p, role:admin, logs, *, *, allow
            p, role:admin, exec, *, */*, allow

            # Developer role - view and sync own apps
            p, role:developer, applications, get, */*, allow
            p, role:developer, applications, sync, */*, allow
            p, role:developer, logs, get, */*, allow

            # Assign admin group
            g, admin, role:admin
          EOT
        }

        # ConfigMap for custom styles/branding (optional)
        cm = {
          "admin.enabled"                  = "true"
          "timeout.reconciliation"         = "180s"
          "timeout.hard.reconciliation"    = "0"
          "application.instanceLabelKey"   = "argocd.argoproj.io/instance"
          "exec.enabled"                   = var.environment != "prod"
          "server.rbac.log.enforce.enable" = "true"
        }
      }
    })
  ]
}

# =============================================================================
# ARGOCD ADMIN CREDENTIALS - From AWS Secrets Manager
# =============================================================================
#
# ArgoCD expects bcrypt-hashed password in argocd-secret
# Store the HASH in AWS Secrets Manager, not plaintext
#
# Generate hash: htpasswd -nbBC 10 "" 'your-password' | tr -d ':\n' | sed 's/$2y/$2a/'

resource "kubectl_manifest" "argocd_admin_secret" {
  count = var.enable_argocd && var.enable_external_secrets ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "external-secrets.io/v1beta1"
    kind       = "ExternalSecret"
    metadata = {
      name      = "argocd-secret"
      namespace = "argocd"
    }
    spec = {
      refreshInterval = "1h"
      secretStoreRef = {
        name = "aws-secrets-manager"
        kind = "ClusterSecretStore"
      }
      target = {
        name           = "argocd-secret"
        creationPolicy = "Merge"  # Merge with existing argocd-secret
        template = {
          metadata = {
            labels = {
              "app.kubernetes.io/part-of" = "argocd"
            }
          }
          data = {
            "admin.password"      = "{{ .argocd_admin_password_hash }}"
            "admin.passwordMtime" = "{{ .argocd_admin_password_mtime }}"
          }
        }
      }
      data = [
        {
            secretKey = "argocd_admin_password_hash"
            remoteRef = {
            key      = var.argocd_secret_name
            property = "argocd_admin_password_hash"
            }
        },
        {
            secretKey = "argocd_admin_password_mtime"
            remoteRef = {
            key      = var.argocd_secret_name
            property = "argocd_admin_password_mtime"
            }
        }
     ]
    }
  })

  depends_on = [
    helm_release.argocd,
    kubectl_manifest.cluster_secret_store
  ]
}

# =============================================================================
# ARGOCD PROJECTS - RBAC boundaries for applications
# =============================================================================

# Infrastructure Project - monitoring, networking, security tools
resource "kubectl_manifest" "argocd_project_infrastructure" {
  count = var.enable_argocd ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "AppProject"
    metadata = {
      name      = "infrastructure"
      namespace = "argocd"
    }
    spec = {
      description = "Infrastructure components - monitoring, networking, security"

      sourceRepos = [
        var.argocd_repo_url,
        "https://prometheus-community.github.io/helm-charts",
        "https://grafana.github.io/helm-charts",
        "https://kubernetes.github.io/ingress-nginx",
        "https://charts.jetstack.io"
      ]

      destinations = [
        { namespace = "monitoring", server = "https://kubernetes.default.svc" },
        { namespace = "ingress-nginx", server = "https://kubernetes.default.svc" },
        { namespace = "cert-manager", server = "https://kubernetes.default.svc" }
      ]

      clusterResourceWhitelist = [
        { group = "", kind = "Namespace" },
        { group = "rbac.authorization.k8s.io", kind = "ClusterRole" },
        { group = "rbac.authorization.k8s.io", kind = "ClusterRoleBinding" },
        { group = "monitoring.coreos.com", kind = "*" },
        { group = "cert-manager.io", kind = "*" }
      ]

      namespaceResourceWhitelist = [
        { group = "*", kind = "*" }
      ]

      # Deny deletions of critical resources
      namespaceResourceBlacklist = [
        { group = "", kind = "ResourceQuota" },
        { group = "", kind = "LimitRange" }
      ]
    }
  })

  depends_on = [helm_release.argocd]
}

# Applications Project - MLflow, fraud detection serving
resource "kubectl_manifest" "argocd_project_applications" {
  count = var.enable_argocd ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "AppProject"
    metadata = {
      name      = "applications"
      namespace = "argocd"
    }
    spec = {
      description = "Business applications - MLflow, fraud detection API"

      sourceRepos = [
        var.argocd_repo_url
      ]

      destinations = [
        { namespace = "mlflow", server = "https://kubernetes.default.svc" },
        { namespace = "staging", server = "https://kubernetes.default.svc" },
        { namespace = "prod", server = "https://kubernetes.default.svc" }
      ]

      clusterResourceWhitelist = [
        { group = "", kind = "Namespace" }
      ]

      namespaceResourceWhitelist = [
        { group = "*", kind = "*" }
      ]

      # Sync windows - only allow prod deploys during business hours
      syncWindows = var.environment == "prod" ? [
        {
          kind         = "allow"
          schedule     = "0 9-17 * * 1-5"  # Mon-Fri 9am-5pm
          duration     = "8h"
          applications = ["*"]
          namespaces   = ["prod"]
        }
      ] : []
    }
  })

  depends_on = [helm_release.argocd]
}

# =============================================================================
# ROOT APPLICATION - App of Apps pattern
# =============================================================================
#
# This application watches argocd/apps/ directory and deploys all Application
# manifests found there. This is the single entry point for GitOps.

resource "kubectl_manifest" "argocd_root_application" {
  count = var.enable_argocd ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = "root"
      namespace = "argocd"
      finalizers = [
        "resources-finalizer.argocd.argoproj.io"
      ]
    }
    spec = {
      project = "default"

      source = {
        repoURL        = var.argocd_repo_url
        targetRevision = var.argocd_target_revision
        path           = "argocd/apps"
      }

      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = "argocd"
      }

      syncPolicy = {
        automated = {
          prune      = true   # Delete resources removed from git
          selfHeal   = true   # Revert manual changes
          allowEmpty = false  # Don't sync if path is empty
        }
        syncOptions = [
          "CreateNamespace=true",
          "PrunePropagationPolicy=foreground",
          "PruneLast=true"
        ]
        retry = {
          limit = 5
          backoff = {
            duration    = "5s"
            factor      = 2
            maxDuration = "3m"
          }
        }
      }
    }
  })

  depends_on = [
    helm_release.argocd,
    kubectl_manifest.argocd_project_infrastructure,
    kubectl_manifest.argocd_project_applications
  ]
}
