# infrastructure/terraform/modules/helm-addons/outputs.tf

# =============================================================================
# STORAGE
# =============================================================================

output "storage_class_name" {
  description = "Name of the default storage class"
  value       = kubernetes_storage_class.gp3.metadata[0].name
}

# =============================================================================
# EXTERNAL SECRETS OPERATOR
# =============================================================================

output "external_secrets_installed" {
  description = "Whether External Secrets Operator is installed"
  value       = var.enable_external_secrets
}

output "external_secrets_role_arn" {
  description = "IAM role ARN for External Secrets Operator"
  value       = var.enable_external_secrets ? aws_iam_role.external_secrets[0].arn : null
}

output "cluster_secret_store_name" {
  description = "Name of the ClusterSecretStore for AWS Secrets Manager"
  value       = var.enable_external_secrets ? "aws-secrets-manager" : null
}

# =============================================================================
# AWS LOAD BALANCER CONTROLLER
# =============================================================================

output "lb_controller_installed" {
  description = "Whether AWS Load Balancer Controller is installed"
  value       = var.enable_aws_load_balancer_controller
}

output "lb_controller_role_arn" {
  description = "IAM role ARN for AWS Load Balancer Controller"
  value       = var.enable_aws_load_balancer_controller ? aws_iam_role.aws_load_balancer_controller[0].arn : null
}

# =============================================================================
# KYVERNO
# =============================================================================

output "kyverno_installed" {
  description = "Whether Kyverno is installed"
  value       = var.enable_kyverno
}

output "kyverno_namespace" {
  description = "Namespace where Kyverno is deployed"
  value       = var.enable_kyverno ? helm_release.kyverno[0].namespace : null
}

# =============================================================================
# ARGOCD
# =============================================================================

output "argocd_installed" {
  description = "Whether ArgoCD is installed"
  value       = var.enable_argocd
}

output "argocd_namespace" {
  description = "Namespace where ArgoCD is deployed"
  value       = var.enable_argocd ? helm_release.argocd[0].namespace : null
}

output "argocd_server_service" {
  description = "ArgoCD server service name for port-forwarding"
  value       = var.enable_argocd ? "argocd-server" : null
}

output "argocd_repo_url" {
  description = "Git repository URL ArgoCD is watching"
  value       = var.enable_argocd ? var.argocd_repo_url : null
}

output "argocd_target_revision" {
  description = "Git branch/tag ArgoCD is tracking"
  value       = var.enable_argocd ? var.argocd_target_revision : null
}

# =============================================================================
# HELPFUL COMMANDS
# =============================================================================

output "argocd_port_forward_command" {
  description = "Command to access ArgoCD UI locally"
  value       = var.enable_argocd ? "kubectl port-forward svc/argocd-server -n argocd 8080:443" : null
}

output "argocd_initial_password_command" {
  description = "Command to get ArgoCD initial admin password (if not using External Secrets)"
  value       = var.enable_argocd ? "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d" : null
}

output "argocd_login_command" {
  description = "Command to login to ArgoCD CLI"
  value       = var.enable_argocd ? "argocd login localhost:8080 --username admin --insecure" : null
}
