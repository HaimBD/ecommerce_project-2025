module "vpc" { source="terraform-aws-modules/vpc/aws" name="${var.project}-vpc" cidr=var.vpc_cidr azs=["${var.region}a","${var.region}b"] public_subnets=var.public_subnets private_subnets=var.private_subnets enable_nat_gateway=true single_nat_gateway=true }
output "vpc_id" { value = module.vpc.vpc_id }
output "public_subnets" { value = module.vpc.public_subnets }
output "private_subnets" { value = module.vpc.private_subnets }
