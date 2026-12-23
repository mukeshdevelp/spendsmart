output "host" {
  value = var.enabled ? var.release_name : ""
}

output "http_port" {
  value = var.http_port
}

output "username" {
  value = var.username
}

output "database_name" {
  value = var.database_name
}

output "password" {
  value     = var.enabled ? random_password.this[0].result : ""
  sensitive = true
}
