variable "region" {
  type    = string
  default = "us-east-1"
}
variable "project" {
  type    = string
  default = "ecommerce"
}
variable "trusted_cidr" {
  type    = string
  default = "0.0.0.0/0"
}
variable "db_username" {
  type    = string
  default = "postgres"
}
variable "db_password" {
  type    = string
  default = "Pa55w.rd"
}
variable "db_name" {
  type    = string
  default = "ordersdb"
}
variable "backup_bucket_name" {
  type    = string
  default = null
}
variable "enable_irsa" {
  type    = bool
  default = true
}
variable "firehose_name" {
  description = "Firehose delivery stream name"
  type        = string
}

variable "kinesis_stream_name" {
  description = "Existing Kinesis Data Stream name"
  type        = string
}

variable "s3_bucket_name" {
  description = "Existing S3 bucket name for delivery"
  type        = string
}

variable "s3_prefix" {
  description = "S3 object prefix for delivered data"
  type        = string
  default     = "firehose/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/hour=!{timestamp:HH}/"
}

variable "error_prefix" {
  description = "S3 prefix for error/backups"
  type        = string
  default     = "firehose/failed/!{firehose:error-output-type}/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"
}

variable "buffer_size_mb" {
  description = "Buffer size in MB (1-128)"
  type        = number
  default     = 64
}

variable "buffer_interval_sec" {
  description = "Buffer interval in seconds (60-900)"
  type        = number
  default     = 300
}

variable "compression_format" {
  description = "Compression format for S3 objects"
  type        = string
  default     = "GZIP"
}


