# VPC module
module "network" {
  source  = "./modules/network"
  region  = var.region
  project = var.project

  vpc_cidr        = "10.0.0.0/16"
  public_subnets  = ["10.0.1.0/24", "10.0.2.0/24"]
  private_subnets = ["10.0.3.0/24", "10.0.4.0/24"]

  # optional
  nat_gateway_single = true
  tags = {
    Project = var.project
    Env     = "dev"
  }
}

# Security group module
module "security" {
  source       = "./modules/security"
  vpc_id       = module.network.vpc_id
  project      = var.project
  trusted_cidr = var.trusted_cidr
  vpc_cidr     = "10.0.0.0/16"

  # Linking between database and SG
  allow_db_from_source_sg_ids = [module.eks.node_security_group_id]


  tags = {
    Project = var.project
    Env     = "dev"
  }
}


# RDS module
module "rds" {
  source = "./modules/rds"

  vpc_id             = module.network.vpc_id
  private_subnet_ids = module.network.private_subnets
  security_group_ids = [module.security.db_sg_id]

  db_username = var.db_username
  db_password = var.db_password
  db_name     = var.db_name
  project     = var.project

  # optional overrides
  instance_class       = "db.t3.micro"
  allocated_storage_gb = 20
  engine_version       = "16.3"
  depends_on           = [module.network, module.security]
}

# Look up your existing key by ALIAS (or use the key ARN directly)
data "aws_kms_key" "eks" {
  key_id = "alias/eks/ecommerce-eks-new1" # <- change to your alias or paste the full key ARN
}

# EKS module
module "eks" {
  source = "./modules/eks"

  project         = var.project
  cluster_version = "1.30"
  vpc_id          = module.network.vpc_id
  subnet_ids      = module.network.private_subnets
  enable_irsa     = var.enable_irsa

  node_group_instance_types = ["t3.medium"]
  node_group_min_size       = 1
  node_group_max_size       = 3
  node_group_desired_size   = 2

  # NEW: pass your existing KMS key ARN to the wrapper
  kms_key_arn = data.aws_kms_key.eks.arn
}



# OpenSearch module
module "opensearch" {
  source       = "./modules/opensearch"
  domain_name  = "${var.project}-search"
  region       = var.region
  vpc_id       = module.network.vpc_id
  subnet_ids   = module.network.private_subnets
  sg_id        = module.security.search_sg_id
  trusted_cidr = var.trusted_cidr

  # Optional, if you want a Route53 record:
  # route53_zone_id = "<Z123ABC...>"
  # dns_name        = "search.dev.example.com"
}


# Kinesis module
module "kinesis" {
  source      = "./modules/kinesis"
  stream_name = "${var.project}-events"
}


module "kinesis_firehose_stream_to_s3" {
  source                = "./modules/firehose"
  firehose_name         = "orders-events-to-s3"
  kinesis_stream_name   = "orders-events"
  s3_bucket_name        = "my-existing-bucket"
}


# S3 resource
resource "aws_s3_bucket" "backups" {
  bucket        = coalesce(var.backup_bucket_name, "${var.project}-backups-${data.aws_caller_identity.current.account_id}")
  force_destroy = false
}

resource "aws_s3_bucket_versioning" "backups" {
  bucket = aws_s3_bucket.backups.id

  versioning_configuration {
    status = "Enabled"
  }
}

# ALB module
locals {
  oidc_provider = replace(module.eks.cluster_oidc_issuer_url, "https://", "")
}

data "aws_iam_policy_document" "lbc" {
  statement {
    effect = "Allow"

    actions = [
      "elasticloadbalancing:*",
      "ec2:Describe*",
      "ec2:CreateSecurityGroup",
      "ec2:DeleteSecurityGroup",
      "ec2:AuthorizeSecurityGroupIngress",
      "ec2:RevokeSecurityGroupIngress",
      "ec2:CreateTags",
      "ec2:DeleteTags",
      "iam:CreateServiceLinkedRole",
      "acm:DescribeCertificate",
      "acm:ListCertificates",
      "acm:GetCertificate",
      "cognito-idp:DescribeUserPoolClient",
      "waf-regional:*",
      "wafv2:*",
      "shield:*"
    ]

    resources = ["*"]
  }
}

resource "aws_iam_policy" "lbc" {
  name   = "${var.project}-aws-load-balancer-controller"
  policy = data.aws_iam_policy_document.lbc.json
}

resource "aws_iam_role" "lbc" {
  name = "${var.project}-lbc-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Effect = "Allow",
      Principal = {
        Federated = module.eks.oidc_provider_arn
      },
      Action = "sts:AssumeRoleWithWebIdentity",
      Condition = {
        StringEquals = {
          "${local.oidc_provider}:sub" = "system:serviceaccount:kube-system:aws-load-balancer-controller",
          "${local.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lbc" {
  role       = aws_iam_role.lbc.name
  policy_arn = aws_iam_policy.lbc.arn
}

resource "kubernetes_service_account" "lbc" {
  metadata {
    name      = "aws-load-balancer-controller"
    namespace = "kube-system"
    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.lbc.arn
    }

  }
  automount_service_account_token = true
  depends_on                      = [module.eks]
}

resource "helm_release" "lbc" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  namespace  = "kube-system"
  version    = "1.8.1"

  depends_on = [
    module.eks,
    kubernetes_service_account.lbc
  ]

  set {
    name  = "clusterName"
    value = module.eks.cluster_name
  }

  set {
    name  = "region"
    value = var.region
  }

  set {
    name  = "vpcId"
    value = module.network.vpc_id
  }

  set {
    name  = "serviceAccount.create"
    value = "false"
  }

  set {
    name  = "serviceAccount.name"
    value = kubernetes_service_account.lbc.metadata[0].name
  }
}

# Metrics server for resource collection(HPA & VPA)
resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  namespace  = "kube-system"
  version    = "3.12.1"

  depends_on = [module.eks]

  set {
    name  = "args"
    value = "{--kubelet-insecure-tls}"
  }
}

data "aws_security_group" "db_sg" {
  id = module.security.db_sg_id
}

data "aws_subnet" "rds_subnet0" {
  id = module.network.private_subnets[0]
}

check "db_sg_and_rds_subnets_same_vpc" {
  assert {
    condition     = data.aws_security_group.db_sg.vpc_id == data.aws_subnet.rds_subnet0.vpc_id
    error_message = "DB Security Group VPC (${data.aws_security_group.db_sg.vpc_id}) != RDS subnets VPC (${data.aws_subnet.rds_subnet0.vpc_id})."
  }
}
