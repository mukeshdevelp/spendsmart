variable "enabled" {
  type    = bool
  default = true
}

variable "repo_root" {
  type = string
}

variable "chart_path" {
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

variable "storage_class" {
  type    = string
  default = "gp2"
}

variable "public_base_url" {
  type = string
}

variable "alb_target_group_arn" {
  type = string
}

variable "alb_target_port" {
  type = number
}

variable "eks_node_autoscaling_groups" {
  description = "Node-group key -> ASG name (from module.eks; keys must be known at plan time)."
  type        = map(string)
  default     = {}
}

variable "eks_node_schedule_wait_seconds" {
  description = "Pause after EKS node groups are ACTIVE before installing Helm workloads."
  type        = number
  default     = 180
}

variable "use_ecr_images" {
  type    = bool
  default = true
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

variable "clickhouse_username" {
  type = string
}

variable "clickhouse_database_name" {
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

variable "keycloak_admin_user" {
  type    = string
  default = "admin"
}

variable "keycloak_demo_user" {
  type    = string
  default = "demo"
}

variable "keycloak_demo_password" {
  type      = string
  default   = "Demo123!"
  sensitive = true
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

variable "encryption_key" {
  type      = string
  sensitive = true
}

variable "harbor_dockerconfig_path" {
  type    = string
  default = ""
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

variable "engine_image_repository" {
  type = string
}

variable "engine_image_tag" {
  type = string
}

variable "cloudsentry_image_repository" {
  type = string
}

variable "cloudsentry_image_tag" {
  type = string
}

variable "deploy_cloudsentry" {
  type = bool
}

variable "create_cloudsentry_secrets" {
  type    = bool
  default = false
}

variable "engine_enabled" {
  type = bool
}

variable "gemini_api_key" {
  type      = string
  default   = ""
  sensitive = true
}

variable "aws_access_key_id" {
  type      = string
  default   = ""
  sensitive = true
}

variable "aws_secret_access_key" {
  type      = string
  default   = ""
  sensitive = true
}

variable "uniteconpro_api_key" {
  type      = string
  default   = ""
  sensitive = true
}