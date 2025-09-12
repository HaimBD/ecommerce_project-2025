variable "project" {
  type = string
}

variable "cluster_version" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "enable_irsa" {
  type = bool
}

variable "node_group_instance_types" {
  type = list(string)
}

variable "node_group_min_size" {
  type = number
}

variable "node_group_max_size" {
  type = number
}

variable "node_group_desired_size" {
  type = number
}

# NEW: bring-your-own KMS key (ARN)
variable "kms_key_arn" {
  type        = string
  description = "Existing KMS key ARN for EKS secrets encryption (customer-managed)"
}
