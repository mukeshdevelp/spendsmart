resource "random_password" "admin" {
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
    admin-user     = var.admin_user
    admin-password = random_password.admin[0].result
    db-password    = var.postgres_password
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
          name  = "keycloak"
          image = var.image
          args  = ["start", "--http-enabled=true", "--hostname-strict=false"]
          port {
            container_port = var.http_port
          }
          env {
            name = "KC_BOOTSTRAP_ADMIN_USERNAME"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.auth[0].metadata[0].name
                key  = "admin-user"
              }
            }
          }
          env {
            name = "KC_BOOTSTRAP_ADMIN_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.auth[0].metadata[0].name
                key  = "admin-password"
              }
            }
          }
          env {
            name  = "KC_DB"
            value = "postgres"
          }
          env {
            name  = "KC_DB_URL"
            value = "jdbc:postgresql://${var.postgres_host}:${var.postgres_port}/${var.postgres_database}"
          }
          env {
            name  = "KC_DB_USERNAME"
            value = var.postgres_username
          }
          env {
            name = "KC_DB_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.auth[0].metadata[0].name
                key  = "db-password"
              }
            }
          }
          env {
            name  = "KC_HEALTH_ENABLED"
            value = "true"
          }
          env {
            name  = "KC_HTTP_ENABLED"
            value = "true"
          }
          env {
            name  = "KC_HOSTNAME_STRICT"
            value = "false"
          }
          readiness_probe {
            tcp_socket {
              port = var.http_port
            }
            initial_delay_seconds = 45
            period_seconds        = 15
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
    type = "NodePort"
    selector = {
      app = var.release_name
    }
    port {
      port        = var.http_port
      target_port = var.http_port
    }
  }
}
