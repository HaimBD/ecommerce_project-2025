# Force RDS into your VPC by creating an explicit subnet group
resource "aws_db_subnet_group" "private" {
  name       = "${var.project}-db-subnets"
  subnet_ids = var.private_subnet_ids
  tags = {
    Project = var.project
    Service = "rds-postgres"
  }
}

# (Optional but helpful) sanity check: SG VPC == subnet VPC
data "aws_subnet" "ref" {
  id = var.private_subnet_ids[0]
}

data "aws_security_group" "dbsg" {
  id = var.security_group_ids[0]
}

check "sg_vpc_matches_subnet_vpc" {
  assert {
    condition     = data.aws_security_group.dbsg.vpc_id == data.aws_subnet.ref.vpc_id
    error_message = "DB SG VPC (${data.aws_security_group.dbsg.vpc_id}) != RDS subnets VPC (${data.aws_subnet.ref.vpc_id})."
  }
}

module "db" {
  source  = "terraform-aws-modules/rds/aws"
  version = "~> 6.6"

  identifier = "${var.project}-postgres"

  engine               = "postgres"
  engine_version       = var.engine_version
  family               = "postgres16"
  major_engine_version = "16"

  instance_class = var.instance_class
  db_name        = var.db_name
  username       = var.db_username
  password       = var.db_password
  port           = 5432

  allocated_storage     = var.allocated_storage_gb
  max_allocated_storage = 100

  multi_az            = false
  publicly_accessible = false
  deletion_protection = false
  skip_final_snapshot = true

  # 🔒 Use our explicit subnet group + your SGs
  create_db_subnet_group = false
  db_subnet_group_name   = aws_db_subnet_group.private.name
  vpc_security_group_ids = var.security_group_ids

  tags = {
    Project = var.project
    Service = "rds-postgres"
  }
}
