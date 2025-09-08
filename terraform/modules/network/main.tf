# Use all available AZs, then slice to the number of subnets provided
data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  # Match the count of public subnets; assumes you pass the same count for private
  azs = slice(data.aws_availability_zones.available.names, 0, length(var.public_subnets))
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "${var.project}-vpc"
  cidr = var.vpc_cidr

  azs             = local.azs
  public_subnets  = var.public_subnets
  private_subnets = var.private_subnets

  enable_dns_support   = true
  enable_dns_hostnames = true

  enable_nat_gateway = true
  single_nat_gateway = var.nat_gateway_single

  # Tag subnets so EKS/ALB can auto-discover for LoadBalancers
  public_subnet_tags = merge(
    var.tags,
    { "kubernetes.io/role/elb" = "1" }
  )

  private_subnet_tags = merge(
    var.tags,
    { "kubernetes.io/role/internal-elb" = "1" }
  )

  tags = var.tags
}
