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
  default     = "GZIP" # UNCOMPRESSED | GZIP | ZIP | Snappy | HADOOP_SNAPPY | ZSTD | Parquet | ORC
}

# Optional: use SSE-KMS for S3 objects written by Firehose (extended_s3_configuration.kms_key_arn)
variable "s3_kms_key_arn" {
  description = "KMS key ARN for encrypting S3 objects (SSE-KMS). Leave null to use bucket default."
  type        = string
  default     = null
}

# Optional: encrypt the Delivery Stream itself (Firehose server-side encryption)
variable "delivery_stream_sse_kms_key_arn" {
  description = "KMS key ARN for Firehose delivery stream encryption. Leave null to skip."
  type        = string
  default     = null
}
