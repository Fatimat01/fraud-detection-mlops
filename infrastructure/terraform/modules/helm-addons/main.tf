
terraform {
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.11"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
    kubectl = {
      source  = "gavinbunney/kubectl"
      version = "~> 1.14"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}


locals {
  oidc_provider_url = replace(
    var.oidc_provider_arn,
    "arn:aws:iam::${split(":", var.oidc_provider_arn)[4]}:oidc-provider/",
    ""
  )
}

# # Wait for cluster to be ready
resource "time_sleep" "wait_for_cluster" {
  depends_on = []

  create_duration = "30s"
}
