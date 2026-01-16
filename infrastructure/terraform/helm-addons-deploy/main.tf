locals {
  target_env   = "dev"
  project_name = "fraud-detection-${local.target_env}"
  cluster_name = local.project_name
}

#data source eks
data "aws_eks_cluster" "this" {
  name = local.cluster_name
}

data "aws_iam_openid_connect_provider" "eks" {
  url = data.aws_eks_cluster.this.identity[0].oidc[0].issuer
}

data "aws_secretsmanager_secret" "secret" {
  name = "eks-secrets"
}

data "aws_secretsmanager_secret_version" "secrets" {
  secret_id = data.aws_secretsmanager_secret.secret.id
}


# Data source: RDS instance for MLflow backend
# RDS credentials from Secrets Manager (created by RDS module)
data "aws_secretsmanager_secret" "rds_credentials" {
  name = "${local.project_name}-db-credentials"
}

data "aws_secretsmanager_secret_version" "rds_credentials" {
  secret_id = data.aws_secretsmanager_secret.rds_credentials.id
}

data "aws_db_instance" "mlflow" {
  db_instance_identifier = "${local.project_name}-postgres"
}

# Parse secrets
locals {
  secrets = jsondecode(data.aws_secretsmanager_secret_version.secrets.secret_string)
  rds_credentials = jsondecode(data.aws_secretsmanager_secret_version.rds_credentials.secret_string)
}

# Data source: S3 bucket for MLflow artifacts
data "aws_s3_bucket" "mlflow_artifacts" {
  bucket = "${local.project_name}-mlflow-artifacts-${data.aws_caller_identity.current.account_id}"
}

data "aws_caller_identity" "current" {}



# Helm Addons Module
module "helm_addons" {
  source = "../modules/helm-addons"
  # providers = {
  #   helm       = helm
  #   kubernetes = kubernetes
  # }
  cluster_name           = data.aws_eks_cluster.this.name
  cluster_endpoint       = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = data.aws_eks_cluster.this.certificate_authority[0].data
  oidc_provider_arn      = data.aws_iam_openid_connect_provider.eks.arn
  environment            = local.target_env
  vpc_id                 = data.aws_eks_cluster.this.vpc_config[0].vpc_id
  aws_region             = var.aws_region
  # Networking
  enable_aws_load_balancer_controller = true

  # External Secrets Operator - required for secrets from AWS SM
  enable_external_secrets = true

  grafana_secret_name     = "eks-secrets"

  enable_argocd = true

  # ==========================================================================
  # ARGOCD CONFIGURATION
  # ==========================================================================

  argocd_repo_url        = var.argocd_repo_url
  argocd_target_revision = var.argocd_target_revision
  argocd_secret_name     = var.argocd_secret_name

  # ==========================================================================
  # KYVERNO / SECURITY CONFIGURATION
  # ==========================================================================
  enable_kyverno      = true
  ecr_registry = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
  github_org   = var.github_org
  github_repo  = var.github_repo
}
