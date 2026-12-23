output "host" {
  value = var.enabled ? var.release_name : ""
}

output "port" {
  value = var.port
}

output "database_name" {
  value = var.database_name
}

output "username" {
  value = var.username
}

output "password" {
  value     = var.enabled ? random_password.this[0].result : ""
  sensitive = true
}

output "namespace" {
  value = var.namespace
}
