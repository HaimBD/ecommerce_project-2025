locals {
  db_ingress_cidrs = length(var.allow_db_from_cidrs) > 0 ? var.allow_db_from_cidrs : [var.vpc_cidr]
}

# General app SG (egress all). Not strictly required for EKS, but useful if you attach it elsewhere.
resource "aws_security_group" "app" {
  name        = "${var.project}-app-sg"
  description = "App SG (egress all)"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, {
    Name = "${var.project}-app-sg"
  })
}

# Database SG (PostgreSQL 5432). Prefer allowing from EKS node SGs; fallback to VPC CIDR.
resource "aws_security_group" "db" {
  name        = "${var.project}-db-sg"
  description = "DB SG (allow 5432 from EKS nodes or CIDR)"
  vpc_id      = var.vpc_id

  # Ingress from specific SGs (e.g., EKS node SG). Each item becomes its own rule.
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

  # Ingress from CIDRs (fallback)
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

  # Egress all so the DB can reach AWS services (e.g., for monitoring/backups) if needed
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, {
    Name = "${var.project}-db-sg"
  })
}

# OpenSearch SG (public domain, restrict to trusted CIDR for HTTPS)
resource "aws_security_group" "search" {
  name        = "${var.project}-search-sg"
  description = "Search SG (443 from trusted CIDR)"
  vpc_id      = var.vpc_id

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

  tags = merge(var.tags, {
    Name = "${var.project}-search-sg"
  })
}
