variable "enabled" {
  description = "CFT PostgresEnabled. Deploy PostgreSQL as a pod."
  type        = bool
  default     = true
}

variable "namespace" {
  type    = string
  default = "spendsmart"
}

variable "release_name" {
  type    = string
  default = "spendsmart-postgres"
}

variable "database_name" {
  description = "CFT PostgresDatabaseName."
  type        = string
  default     = "cloudsentry"
}

variable "username" {
  description = "CFT PostgresUsername."
  type        = string
  default     = "spendsmart"
}

variable "port" {
  description = "CFT PostgresPort."
  type        = number
  default     = 5432
}

variable "keycloak_database_name" {
  description = "Extra database created for Keycloak."
  type        = string
  default     = "keycloak"
}

variable "storage_size" {
  type    = string
  default = "10Gi"
}

variable "image" {
  type    = string
  default = "postgres:16"
}
