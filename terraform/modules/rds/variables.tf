variable "vpc_id" {
  description = "VPC ID (not directly used by the RDS module, kept for interface clarity)"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for the DB subnet group"
  type        = list(string)
}

variable "security_group_ids" {
  description = "Security groups to attach to the DB instance (e.g., the DB SG from the security module)"
  type        = list(string)
}

variable "db_username" {
  type = string
}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "db_name" {
  type = string
}

variable "project" {
  type = string
}

# Optional tuning knobs with sensible defaults
variable "instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "allocated_storage_gb" {
  type    = number
  default = 20
}

variable "engine_version" {
  type    = string
  default = "16.3"
}
