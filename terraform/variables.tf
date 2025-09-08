variable "region"   {
    type = string
    default = "us-east-1"
    }
variable "project"  {
    type = string
    default = "ecommerce"
    }
variable "trusted_cidr" {
    type = string
     default = "0.0.0.0/0"
     }
variable "db_username" {
    type = string
    default = "postgres"
    }
variable "db_password" {
    type = string
    default = "Pa55w.rd"
    }
variable "db_name"     {
    type = string
    default = "ordersdb"
    }
variable "backup_bucket_name" {
    type = string
    default = null
    }
variable "enable_irsa" {
  type    = bool
  default = true
}