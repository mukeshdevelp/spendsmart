resource "random_password" "this" {
  count   = var.enabled ? 1 : 0
  length  = 20
  special = false
}

resource "kubernetes_namespace_v1" "this" {
  count = var.enabled ? 1 : 0

  metadata {
    name = var.namespace
  }
}

resource "kubernetes_secret_v1" "auth" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "${var.release_name}-auth"
    namespace = var.namespace
  }

  data = {
    postgres-password = random_password.this[0].result
    username          = var.username
    database          = var.database_name
  }

  depends_on = [kubernetes_namespace_v1.this]
}

resource "kubernetes_config_map_v1" "initdb" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "${var.release_name}-initdb"
    namespace = var.namespace
  }

  data = {
    "01-keycloak.sql" = "CREATE DATABASE ${var.keycloak_database_name};"
  }

  depends_on = [kubernetes_namespace_v1.this]
}

resource "kubernetes_persistent_volume_claim_v1" "this" {
  count = var.enabled ? 1 : 0

  wait_until_bound = false

  metadata {
    name      = "${var.release_name}-data"
    namespace = var.namespace
  }

  spec {
    access_modes = ["ReadWriteOnce"]
    resources {
      requests = {
        storage = var.storage_size
      }
    }
  }

  depends_on = [kubernetes_namespace_v1.this]
}

resource "kubernetes_deployment_v1" "this" {
  count = var.enabled ? 1 : 0

  wait_for_rollout = false

  metadata {
    name      = var.release_name
    namespace = var.namespace
    labels = {
      app = var.release_name
    }
  }

  spec {
    replicas = 1
    selector {
      match_labels = {
        app = var.release_name
      }
    }
    template {
      metadata {
        labels = {
          app = var.release_name
        }
      }
      spec {
        container {
          name  = "postgres"
          image = var.image
          port {
            container_port = var.port
          }
          env {
            name  = "POSTGRES_USER"
            value = var.username
          }
          env {
            name  = "POSTGRES_DB"
            value = var.database_name
          }
          env {
            name = "POSTGRES_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.auth[0].metadata[0].name
                key  = "postgres-password"
              }
            }
          }
          volume_mount {
            name       = "data"
            mount_path = "/var/lib/postgresql/data"
          }
          volume_mount {
            name       = "initdb"
            mount_path = "/docker-entrypoint-initdb.d"
          }
          readiness_probe {
            tcp_socket {
              port = var.port
            }
            initial_delay_seconds = 10
            period_seconds        = 10
          }
        }
        volume {
          name = "data"
          persistent_volume_claim {
            claim_name = kubernetes_persistent_volume_claim_v1.this[0].metadata[0].name
          }
        }
        volume {
          name = "initdb"
          config_map {
            name = kubernetes_config_map_v1.initdb[0].metadata[0].name
          }
        }
      }
    }
  }
}

resource "kubernetes_service_v1" "this" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = var.release_name
    namespace = var.namespace
  }

  spec {
    selector = {
      app = var.release_name
    }
    port {
      port        = var.port
      target_port = var.port
    }
  }
}

resource "kubernetes_secret_v1" "app_config" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "postgres-config"
    namespace = var.namespace
  }

  data = {
    POSTGRES_HOST     = var.release_name
    POSTGRES_PORT     = tostring(var.port)
    POSTGRES_DB       = var.database_name
    POSTGRES_USER     = var.username
    POSTGRES_PASSWORD = random_password.this[0].result
  }

  depends_on = [kubernetes_namespace_v1.this]
}
