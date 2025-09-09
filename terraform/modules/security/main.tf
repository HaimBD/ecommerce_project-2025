locals {
  db_ingress_cidrs = length(var.allow_db_from_cidrs) > 0 ? var.allow_db_from_cidrs : [var.vpc_cidr]
  vpc_suffix       = substr(replace(var.vpc_id, "vpc-", ""), 0, 8)
}

# App SG (egress all)
resource "aws_security_group" "app" {
  name        = "${var.project}-app-sg-${local.vpc_suffix}"
  description = "App SG (egress all)"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.project}-app-sg" })
}

# DB SG (PostgreSQL 5432)
resource "aws_security_group" "db" {
  name        = "${var.project}-db-sg-${local.vpc_suffix}"
  description = "DB SG (allow 5432 from EKS nodes or CIDR)"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }

  # Ingress from specific SGs (e.g., EKS node SG)
  dynamic "ingress" {
    for_each = var.allow_db_from_source_sg_ids
    content {
      description     = "Postgres from SG ${ingress.value}"
      from_port       = 5432
      to_port         = 5432
      protocol        = "tcp"
      security_groups = [ingress.value]
    }
  }

  # Fallback ingress from CIDRs
  dynamic "ingress" {
    for_each = local.db_ingress_cidrs
    content {
      description = "Postgres from CIDR ${ingress.value}"
      from_port   = 5432
      to_port     = 5432
      protocol    = "tcp"
      cidr_blocks = [ingress.value]
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.project}-db-sg" })
}

# OpenSearch SG (HTTPS from trusted CIDR)
resource "aws_security_group" "search" {
  name        = "${var.project}-search-sg-${local.vpc_suffix}"
  description = "Search SG (443 from trusted CIDR)"
  vpc_id      = var.vpc_id

  lifecycle {
    create_before_destroy = true
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.trusted_cidr]
    description = "HTTPS from trusted CIDR"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.project}-search-sg" })
}
