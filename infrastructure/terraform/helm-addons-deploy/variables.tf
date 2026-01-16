# infrastructure/terraform/environments/dev/variables.tf

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "fraud-detection"
}

variable "environment" {
  description = "Environment"
  type        = string
  default     = "dev"
}


variable "github_org" {
  description = "GitHub organization name"
  type        = string
  default     = "Fatimat01"
}

variable "github_repo" {
  description = "GitHub repository name"
  type        = string
  default     = "fraud-detection-mlops"
}

variable "argocd_repo_url" {
  description = "Git repository URL for ArgoCD to watch"
  type        = string
  default     = "https://github.com/Fatimat01/fraud-detection-mlops.git"
}

variable "argocd_target_revision" {
  description = "Git branch/tag for ArgoCD to track"
  type        = string
  default     = "main"
}

variable "argocd_secret_name" {
  description = "AWS Secrets Manager secret name containing ArgoCD credentials"
  type        = string
  default     = "eks-secrets"
}
