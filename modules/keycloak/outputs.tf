output "host" {
  value = var.enabled ? var.release_name : ""
}

output "service_name" {
  value = var.enabled ? var.release_name : ""
}

output "url" {
  value = var.enabled ? "http://${var.release_name}.${var.namespace}.svc.cluster.local:${var.http_port}" : ""
}

output "realm" {
  value = var.realm
}

output "client_id" {
  value = var.client_id
}

output "namespace" {
  value = var.namespace
}
