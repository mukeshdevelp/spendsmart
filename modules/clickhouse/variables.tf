variable "enabled" {
  description = "CFT ClickHouseEnabled. Deploy ClickHouse as a pod."
  type        = bool
  default     = true
}

variable "namespace" {
  type    = string
  default = "spendsmart"
}

variable "release_name" {
  type    = string
  default = "spendsmart-clickhouse"
}

variable "database_name" {
  description = "CFT ClickHouseDatabaseName."
  type        = string
  default     = "spendsmart"
}

variable "username" {
  description = "CFT ClickHouseUsername."
  type        = string
  default     = "spendsmart"
}

variable "http_port" {
  description = "CFT ClickHouseHttpPort."
  type        = number
  default     = 8123
}

variable "native_port" {
  description = "CFT ClickHouseNativePort."
  type        = number
  default     = 9000
}

variable "storage_size" {
  type    = string
  default = "20Gi"
}

variable "image" {
  type    = string
  default = "clickhouse/clickhouse-server:24.8"
}
