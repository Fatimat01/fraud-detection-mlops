# # Create MLflow database in existing RDS instance

# resource "kubernetes_job" "mlflow_db_init" {
#   count = var.enable_mlflow ? 1 : 0

#   metadata {
#     name      = "mlflow-db-init"
#     namespace = "mlflow"
#   }

#   spec {
#     template {
#       metadata {
#         labels = {
#           app = "mlflow-db-init"
#         }
#       }

#       spec {
#         restart_policy = "Never"

#         container {
#           name  = "db-init"
#           image = "postgres:16-alpine"

#           command = ["/bin/sh", "-c"]
#           args = [
#             <<-EOT
#             # Wait for RDS to be available
#             until pg_isready -h $DB_HOST -p 5432 -U $DB_ADMIN_USER; do
#               echo "Waiting for database..."
#               sleep 2
#             done

#             # Create MLflow database if it doesn't exist
#             PGPASSWORD=$DB_ADMIN_PASSWORD psql -h $DB_HOST -U $DB_ADMIN_USER -d postgres -tc \
#               "SELECT 1 FROM pg_database WHERE datname = 'mlflow'" | grep -q 1 || \
#             PGPASSWORD=$DB_ADMIN_PASSWORD psql -h $DB_HOST -U $DB_ADMIN_USER -d postgres -c \
#               "CREATE DATABASE mlflow"

#             # Create MLflow user if it doesn't exist
#             PGPASSWORD=$DB_ADMIN_PASSWORD psql -h $DB_HOST -U $DB_ADMIN_USER -d postgres -tc \
#               "SELECT 1 FROM pg_roles WHERE rolname = '$MLFLOW_USER'" | grep -q 1 || \
#             PGPASSWORD=$DB_ADMIN_PASSWORD psql -h $DB_HOST -U $DB_ADMIN_USER -d postgres -c \
#               "CREATE USER $MLFLOW_USER WITH PASSWORD '$MLFLOW_PASSWORD'"

#             # Grant privileges
#             PGPASSWORD=$DB_ADMIN_PASSWORD psql -h $DB_HOST -U $DB_ADMIN_USER -d postgres -c \
#               "GRANT ALL PRIVILEGES ON DATABASE mlflow TO $MLFLOW_USER"

#             PGPASSWORD=$DB_ADMIN_PASSWORD psql -h $DB_HOST -U $DB_ADMIN_USER -d mlflow -c \
#               "GRANT ALL ON SCHEMA public TO $MLFLOW_USER"

#             echo "MLflow database initialized successfully"
#             EOT
#           ]

#           env {
#             name  = "DB_HOST"
#             value = var.mlflow_db_host
#           }

#           env {
#             name = "DB_ADMIN_USER"
#             value_from {
#               secret_key_ref {
#                 name = "mlflow-db-admin"
#                 key  = "username"
#               }
#             }
#           }

#           env {
#             name = "DB_ADMIN_PASSWORD"
#             value_from {
#               secret_key_ref {
#                 name = "mlflow-db-admin"
#                 key  = "password"
#               }
#             }
#           }

#           env {
#             name  = "MLFLOW_USER"
#             value = var.mlflow_db_username
#           }

#           env {
#             name = "MLFLOW_PASSWORD"
#             value_from {
#               secret_key_ref {
#                 name = "mlflow-backend-secret"
#                 key  = "password"
#               }
#             }
#           }
#         }
#       }
#     }

#     backoff_limit = 3
#   }

#   wait_for_completion = true
#   timeouts {
#     create = "5m"
#   }

#   depends_on = [
#     kubernetes_namespace.mlflow,
#     kubernetes_secret.mlflow_db_admin,
#     kubernetes_secret.mlflow_backend
#   ]
# }

# # Secret for RDS admin credentials (from Secrets Manager)
# resource "kubernetes_secret" "mlflow_db_admin" {
#   count = var.enable_mlflow ? 1 : 0

#   metadata {
#     name      = "mlflow-db-admin"
#     namespace = kubernetes_namespace.mlflow[0].metadata[0].name
#   }

#   data = {
#     username = var.rds_admin_username
#     password = var.rds_admin_password
#   }

#   depends_on = [kubernetes_namespace.mlflow]
# }
