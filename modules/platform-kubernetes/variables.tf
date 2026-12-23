variable "enabled" {
  type    = bool
  default = true
}

variable "repo_root" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "eks_cluster_name" {
  type = string
}

variable "apps_namespace" {
  type = string
}

variable "postgres_enabled" {
  type = bool
}

variable "clickhouse_enabled" {
  type = bool
}

variable "keycloak_enabled" {
  type = bool
}

variable "postgres_username" {
  type = string
}

variable "postgres_database_name" {
  type = string
}

variable "keycloak_database_name" {
  type = string
}

variable "keycloak_realm" {
  type = string
}

variable "keycloak_client_id" {
  type = string
}

variable "postgres_password" {
  type      = string
  sensitive = true
}

variable "clickhouse_password" {
  type      = string
  sensitive = true
}

variable "keycloak_admin_password" {
  type      = string
  sensitive = true
}

variable "harbor_dockerconfig_path" {
  type    = string
  default = ""
}

variable "helm_chart_branch" {
  type = string
}

variable "helm_release_name" {
  type = string
}

variable "backend_image_repository" {
  type = string
}

variable "backend_image_tag" {
  type = string
}

variable "frontend_image_repository" {
  type = string
}

variable "frontend_image_tag" {
  type = string
}

variable "deploy_cloudsentry" {
  type    = bool
  default = false
}

variable "engine_enabled" {
  type    = bool
  default = false
}