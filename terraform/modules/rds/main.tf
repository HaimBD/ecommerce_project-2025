module "db" {
  source  = "terraform-aws-modules/rds/aws"
  version = "~> 6.6" # recent rds module

  identifier = "${var.project}-postgres"

  engine               = "postgres"
  engine_version       = var.engine_version
  family               = "postgres16"  # parameter group family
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

  vpc_security_group_ids = var.security_group_ids
  subnet_ids             = var.private_subnet_ids

  # Optionally tag things
  tags = {
    Project = var.project
    Service = "rds-postgres"
  }
}
