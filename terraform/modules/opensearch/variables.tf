variable "domain_name"   { type = string }
variable "region"        { type = string }
variable "vpc_id"        { type = string }
variable "subnet_ids"    { type = list(string) }
variable "sg_id"         { type = string }
variable "trusted_cidr"  { type = string }
variable "tags"          {
    type = map(string)
    default = {}
    }

# Optional Route53 wiring
variable "route53_zone_id" {
    type = string
    default = null
    }
variable "dns_name"        {
    type = string
    default = null
    }
