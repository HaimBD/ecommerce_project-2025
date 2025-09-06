variable "region"   { type = string, default = "us-east-1" }
variable "project"  { type = string, default = "orders-demo" }
variable "trusted_cidr" { type = string, default = "0.0.0.0/0" }
variable "db_username" { type = string, default = "appuser" }
variable "db_password" { type = string, default = "apppass" }
variable "db_name"     { type = string, default = "ordersdb" }
variable "app_image" { type = string, default = "REPLACE_ME_ECR/orders:latest" }
variable "backup_bucket_name" { type = string, default = null }
