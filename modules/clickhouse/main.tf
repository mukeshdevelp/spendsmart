resource "random_password" "this" {
  count   = var.enabled ? 1 : 0
  length  = 20
  special = false
}

resource "kubernetes_secret_v1" "auth" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "${var.release_name}-auth"
    namespace = var.namespace
  }

  data = {
    username = var.username
    password = random_password.this[0].result
    database = var.database_name
  }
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
          name  = "clickhouse"
          image = var.image
          port {
            container_port = var.http_port
            name           = "http"
          }
          port {
            container_port = var.native_port
            name           = "native"
          }
          env {
            name  = "CLICKHOUSE_USER"
            value = var.username
          }
          env {
            name  = "CLICKHOUSE_DB"
            value = var.database_name
          }
          env {
            name = "CLICKHOUSE_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.auth[0].metadata[0].name
                key  = "password"
              }
            }
          }
          volume_mount {
            name       = "data"
            mount_path = "/var/lib/clickhouse"
          }
          readiness_probe {
            http_get {
              path = "/ping"
              port = var.http_port
            }
            initial_delay_seconds = 15
            period_seconds        = 10
          }
        }
        volume {
          name = "data"
          persistent_volume_claim {
            claim_name = kubernetes_persistent_volume_claim_v1.this[0].metadata[0].name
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
      name        = "http"
      port        = var.http_port
      target_port = var.http_port
    }
    port {
      name        = "native"
      port        = var.native_port
      target_port = var.native_port
    }
  }
}

resource "kubernetes_secret_v1" "app_clickhouse" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "clickhouse"
    namespace = var.namespace
  }

  data = {
    CLICKHOUSE_HOST     = var.release_name
    CLICKHOUSE_PORT     = tostring(var.http_port)
    CLICKHOUSE_DB       = var.database_name
    CLICKHOUSE_USER     = var.username
    CLICKHOUSE_PASSWORD = random_password.this[0].result
  }
}

resource "kubernetes_secret_v1" "app_clickhouse_db" {
  count = var.enabled ? 1 : 0

  metadata {
    name      = "clickhouse-db"
    namespace = var.namespace
  }

  data = {
    CLICKHOUSE_HOST     = var.release_name
    CLICKHOUSE_PORT     = tostring(var.http_port)
    CLICKHOUSE_DB       = var.database_name
    CLICKHOUSE_USER     = var.username
    CLICKHOUSE_PASSWORD = random_password.this[0].result
  }
}
