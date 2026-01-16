# infrastructure/terraform/helm-addons-deploy/outputs.tf

# =============================================================================
# CLUSTER INFO
# =============================================================================

output "cluster_name" {
  description = "EKS cluster name"
  value       = data.aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  description = "EKS cluster endpoint"
  value       = data.aws_eks_cluster.this.endpoint
}

# =============================================================================
# BOOTSTRAP COMPONENTS STATUS
# =============================================================================

output "storage_class_name" {
  description = "Default storage class name"
  value       = module.helm_addons.storage_class_name
}

output "external_secrets_installed" {
  description = "Whether External Secrets Operator is installed"
  value       = module.helm_addons.external_secrets_installed
}

output "lb_controller_installed" {
  description = "Whether AWS Load Balancer Controller is installed"
  value       = module.helm_addons.lb_controller_installed
}

output "kyverno_installed" {
  description = "Whether Kyverno is installed"
  value       = module.helm_addons.kyverno_installed
}

output "argocd_installed" {
  description = "Whether ArgoCD is installed"
  value       = module.helm_addons.argocd_installed
}

# =============================================================================
# ARGOCD ACCESS
# =============================================================================

output "argocd_namespace" {
  description = "ArgoCD namespace"
  value       = module.helm_addons.argocd_namespace
}

output "argocd_repo_url" {
  description = "Git repository ArgoCD is watching"
  value       = module.helm_addons.argocd_repo_url
}

output "argocd_target_revision" {
  description = "Git branch ArgoCD is tracking"
  value       = module.helm_addons.argocd_target_revision
}

# =============================================================================
# HELPFUL COMMANDS
# =============================================================================

output "argocd_port_forward" {
  description = "Command to access ArgoCD UI"
  value       = module.helm_addons.argocd_port_forward_command
}

output "argocd_get_password" {
  description = "Command to get ArgoCD admin password"
  value       = module.helm_addons.argocd_initial_password_command
}

output "argocd_login" {
  description = "Command to login to ArgoCD CLI"
  value       = module.helm_addons.argocd_login_command
}

# =============================================================================
# NEXT STEPS
# =============================================================================

output "next_steps" {
  description = "What to do after terraform apply"
  value       = <<-EOT

    ============================================================
    BOOTSTRAP COMPLETE - ArgoCD is now managing applications
    ============================================================

    1. Access ArgoCD UI:
       ${module.helm_addons.argocd_port_forward_command}
       Then open: https://localhost:8080

    2. Login credentials:
       Username: admin
       Password: (from AWS Secrets Manager: ${var.argocd_secret_name})

    3. Verify ArgoCD is syncing:
       kubectl get applications -n argocd

    4. ArgoCD will now deploy from:
       Repo:   ${var.argocd_repo_url}
       Branch: ${var.argocd_target_revision}
       Path:   argocd/apps/

    5. Applications managed by ArgoCD:
       - Prometheus + Grafana + Loki (monitoring)
       - Ingress NGINX + cert-manager (networking)
       - MLflow (ML platform)
       - Fraud detection serving (staging/prod)

    ============================================================
  EOT
}
