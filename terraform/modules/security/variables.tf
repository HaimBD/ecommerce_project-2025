variable "vpc_id" {
  type = string
}

variable "project" {
  type    = string
  default = "orders-demo"
}

variable "trusted_cidr" {
  description = "CIDR allowed to access OpenSearch (e.g., your office IP)"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR, used as fallback for DB ingress if no SGs are provided"
  type        = string
}

variable "allow_db_from_source_sg_ids" {
  description = "Optional: Security Group IDs allowed to reach Postgres (e.g., EKS node SG). If empty, falls back to allow_db_from_cidrs."
  type        = list(string)
  default     = []
}

variable "allow_db_from_cidrs" {
  description = "Optional: CIDRs allowed to reach Postgres. If empty, defaults to [vpc_cidr]."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Common tags to apply to all SGs"
  type        = map(string)
  default     = {}
}
