variable "enabled" {
  description = "CFT KeycloakEnabled. Deploy Keycloak as a pod."
  type        = bool
  default     = true
}

variable "namespace" {
  type    = string
  default = "spendsmart"
}

variable "release_name" {
  type    = string
  default = "spendsmart-keycloak"
}

variable "admin_user" {
  description = "CFT KeycloakAdminUser."
  type        = string
  default     = "admin"
}

variable "http_port" {
  description = "CFT KeycloakHttpPort."
  type        = number
  default     = 8080
}

variable "postgres_host" {
  type = string
}

variable "postgres_port" {
  type    = number
  default = 5432
}

variable "postgres_username" {
  type = string
}

variable "postgres_password" {
  type      = string
  sensitive = true
}

variable "postgres_database" {
  description = "CFT KeycloakDatabaseName."
  type        = string
  default     = "keycloak"
}

variable "realm" {
  description = "CFT KeycloakRealm."
  type        = string
  default     = "uniteconpro"
}

variable "client_id" {
  description = "CFT KeycloakClientId."
  type        = string
  default     = "uniteconpro"
}

variable "image" {
  type    = string
  default = "quay.io/keycloak/keycloak:26.0"
}
