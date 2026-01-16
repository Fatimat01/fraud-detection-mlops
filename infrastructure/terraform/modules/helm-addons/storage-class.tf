# infrastructure/terraform/modules/helm-addons/storage-class.tf

# GP3 StorageClass for EBS volumes
# Required by: Prometheus, Grafana, Loki, and any PVC-based workloads

#   - PVCs fail if StorageClass doesn't exist
#   - Must exist before any stateful application deploys
#   - Foundation layer, rarely changes

resource "kubernetes_storage_class" "gp3" {
  metadata {
    name = "gp3"

    annotations = {
      # Set as default so PVCs without explicit storageClassName use gp3
      "storageclass.kubernetes.io/is-default-class" = "true"
    }
  }

  # EBS CSI driver (installed as EKS addon in eks module)
  storage_provisioner = "ebs.csi.aws.com"

  # Delete PV when PVC is deleted (use "Retain" for prod data if needed)
  reclaim_policy = "Delete"

  # Wait for pod scheduling before provisioning volume
  # Ensures volume is created in same AZ as pod
  volume_binding_mode = "WaitForFirstConsumer"

  # Allow PVC resize without recreating
  allow_volume_expansion = true

  parameters = {
    type   = "gp3"      # GP3 is cheaper and faster than GP2
    fsType = "ext4"
  }

  depends_on = [time_sleep.wait_for_cluster]
}

# Optionally remove default from gp2 if it exists
resource "kubernetes_annotations" "remove_gp2_default" {
  api_version = "storage.k8s.io/v1"
  kind        = "StorageClass"
  metadata {
    name = "gp2"
  }

  annotations = {
    "storageclass.kubernetes.io/is-default-class" = "false"
  }

  force = true

  depends_on = [kubernetes_storage_class.gp3]

  # Ignore if gp2 doesn't exist
  lifecycle {
    ignore_changes = [annotations]
  }
}
