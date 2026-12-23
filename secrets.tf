resource "random_password" "postgres" {
  count   = var.deploy_kubernetes_workloads && var.postgres_enabled && var.postgres_password == "" ? 1 : 0
  length  = 20
  special = false
}

resource "random_password" "clickhouse" {
  count   = var.deploy_kubernetes_workloads && var.clickhouse_enabled && var.clickhouse_password == "" ? 1 : 0
  length  = 20
  special = false
}

resource "random_password" "keycloak_admin" {
  count   = var.deploy_kubernetes_workloads && var.keycloak_enabled && var.keycloak_admin_password == "" ? 1 : 0
  length  = 20
  special = false
}

resource "random_password" "encryption_key" {
  count   = var.deploy_kubernetes_workloads && var.encryption_key == "" ? 1 : 0
  length  = 32
  special = false
}

locals {
  effective_postgres_password       = var.postgres_password != "" ? var.postgres_password : try(random_password.postgres[0].result, "")
  effective_clickhouse_password     = var.clickhouse_password != "" ? var.clickhouse_password : try(random_password.clickhouse[0].result, "")
  effective_keycloak_admin_password = var.keycloak_admin_password != "" ? var.keycloak_admin_password : try(random_password.keycloak_admin[0].result, "")
  effective_encryption_key          = var.encryption_key != "" ? var.encryption_key : try(random_password.encryption_key[0].result, "")
  public_base_url = (
    var.public_base_url != ""
    ? trim(var.public_base_url, "/")
    : "http://${module.eks.alb_dns_name}"
  )
}