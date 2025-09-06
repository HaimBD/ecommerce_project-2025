module "network" {
  source   = "./modules/network"
  region   = var.region
  project  = var.project
  vpc_cidr        = "10.0.0.0/16"
  public_subnets  = ["10.0.1.0/24","10.0.2.0/24"]
  private_subnets = ["10.0.3.0/24","10.0.4.0/24"]
}

module "security" {
  source       = "./modules/security"
  vpc_id       = module.network.vpc_id
  project      = var.project
  trusted_cidr = var.trusted_cidr
  vpc_cidr     = "10.0.0.0/16"
}

module "rds" {
  source               = "./modules/rds"
  vpc_id               = module.network.vpc_id
  private_subnet_ids   = module.network.private_subnets
  security_group_ids   = [ module.security.app_sg_id, module.security.db_sg_id ]
  db_username          = var.db_username
  db_password          = var.db_password
  db_name              = var.db_name
  project              = var.project
}

module "opensearch" {
  source       = "./modules/opensearch"
  domain_name  = "${var.project}-search"
  region       = var.region
  vpc_id       = module.network.vpc_id
  subnet_ids   = module.network.private_subnets
  sg_id        = module.security.search_sg_id
  trusted_cidr = var.trusted_cidr
}

module "kinesis" {
  source      = "./modules/kinesis"
  stream_name = "${var.project}-events"
}

resource "aws_s3_bucket" "backups" {
  bucket = coalesce(var.backup_bucket_name, "${var.project}-backups-${data.aws_caller_identity.current.account_id}")
  force_destroy = false
}
resource "aws_s3_bucket_versioning" "backups" {
  bucket = aws_s3_bucket.backups.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_ecr_repository" "orders" {
  name                 = "${var.project}-orders"
  image_tag_mutability = "MUTABLE"
  image_scanning_configuration { scan_on_push = true }
  force_delete = true
}
output "ecr_repository_url" { value = aws_ecr_repository.orders.repository_url }

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.24"
  cluster_name    = "${var.project}-eks"
  cluster_version = "1.30"
  cluster_endpoint_public_access = true
  vpc_id     = module.network.vpc_id
  subnet_ids = module.network.private_subnets
  enable_irsa = true
  eks_managed_node_groups = {
    default = { instance_types = ["t3.medium"], min_size = 1, max_size = 3, desired_size = 2 }
  }
  cluster_addons = {
    coredns            = { most_recent = true }
    kube-proxy         = { most_recent = true }
    vpc-cni            = { most_recent = true }
    aws-ebs-csi-driver = { most_recent = true }
  }
}

locals { oidc_provider = replace(module.eks.cluster_oidc_issuer_url, "https://", "") }
data "aws_iam_policy_document" "lbc" {
  statement {
    effect  = "Allow"
    actions = ["elasticloadbalancing:*","ec2:Describe*","ec2:CreateSecurityGroup","ec2:DeleteSecurityGroup","ec2:AuthorizeSecurityGroupIngress","ec2:RevokeSecurityGroupIngress","ec2:CreateTags","ec2:DeleteTags","iam:CreateServiceLinkedRole","acm:DescribeCertificate","acm:ListCertificates","acm:GetCertificate","cognito-idp:DescribeUserPoolClient","waf-regional:*","wafv2:*","shield:*"]
    resources = ["*"]
  }
}
resource "aws_iam_policy" "lbc" { name = "${var.project}-aws-load-balancer-controller"; policy = data.aws_iam_policy_document.lbc.json }
resource "aws_iam_role" "lbc" {
  name = "${var.project}-lbc-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Effect = "Allow",
      Principal = { Federated = module.eks.oidc_provider_arn },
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
resource "aws_iam_role_policy_attachment" "lbc" { role = aws_iam_role.lbc.name  policy_arn = aws_iam_policy.lbc.arn }
resource "kubernetes_service_account" "lbc" {
  metadata { name = "aws-load-balancer-controller" namespace = "kube-system" annotations = { "eks.amazonaws.com/role-arn" = aws_iam_role.lbc.arn } }
  automount_service_account_token = true
}
resource "helm_release" "lbc" {
  name = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart = "aws-load-balancer-controller"
  namespace = "kube-system"
  version = "1.8.1"
  depends_on = [ module.eks, kubernetes_service_account.lbc ]
  set { name = "clusterName"; value = module.eks.cluster_name }
  set { name = "region"; value = var.region }
  set { name = "vpcId"; value = module.network.vpc_id }
  set { name = "serviceAccount.create"; value = "false" }
  set { name = "serviceAccount.name"; value = kubernetes_service_account.lbc.metadata[0].name }
}

resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  namespace  = "kube-system"
  version    = "3.12.1"
  depends_on = [ module.eks ]
  set { name = "args"; value = "{--kubelet-insecure-tls}" }
}

resource "kubernetes_namespace" "orders" { metadata { name = "orders" } depends_on = [ module.eks ] }
resource "kubernetes_secret_v1" "orders_env" {
  metadata { name = "orders-env"; namespace = kubernetes_namespace.orders.metadata[0].name }
  type = "Opaque"
  data = {
    AWS_REGION          = base64encode(var.region)
    DB_HOST             = base64encode(regex("^([^:]+)", module.rds.endpoint))
    DB_PORT             = base64encode("5432")
    DB_USER             = base64encode(var.db_username)
    DB_PASS             = base64encode(var.db_password)
    DB_NAME             = base64encode(var.db_name)
    OPENSEARCH_ENDPOINT = base64encode(module.opensearch.endpoint)
    OPENSEARCH_INDEX    = base64encode("orders")
    OPENSEARCH_SIGV4    = base64encode("true")
    KINESIS_STREAM      = base64encode(module.kinesis.stream_name)
  }
  depends_on = [ module.eks ]
}
resource "kubernetes_deployment_v1" "orders_api" {
  metadata { name = "orders-api"; namespace = kubernetes_namespace.orders.metadata[0].name labels = { app = "orders-api" } }
  spec {
    replicas = 2
    selector { match_labels = { app = "orders-api" } }
    template {
      metadata { labels = { app = "orders-api" } }
      spec {
        container {
          name  = "api"
          image = var.app_image
          port { container_port = 5000 }
          env_from { secret_ref { name = kubernetes_secret_v1.orders_env.metadata[0].name } }
          readiness_probe { http_get { path = "/health"; port = 5000 } initial_delay_seconds = 5  period_seconds = 10 }
          liveness_probe  { http_get { path = "/health"; port = 5000 } initial_delay_seconds = 10 period_seconds = 20 }
        }
      }
    }
  }
  depends_on = [ module.eks, helm_release.lbc ]
}
resource "kubernetes_service_v1" "orders_svc" {
  metadata { name = "orders-svc"; namespace = kubernetes_namespace.orders.metadata[0].name labels = { app = "orders-api" } }
  spec { selector = { app = "orders-api" } port { port = 5000 target_port = 5000 } type = "NodePort" }
  depends_on = [ kubernetes_deployment_v1.orders_api ]
}
resource "kubernetes_ingress_v1" "orders_ing" {
  metadata {
    name = "orders-ing"
    namespace = kubernetes_namespace.orders.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class"            = "alb"
      "alb.ingress.kubernetes.io/scheme"       = "internet-facing"
      "alb.ingress.kubernetes.io/target-type"  = "ip"
      "alb.ingress.kubernetes.io/listen-ports" = "[{\"HTTP\":80}]"
    }
  }
  spec {
    ingress_class_name = "alb"
    rule {
      http {
        path {
          path = "/"
          path_type = "Prefix"
          backend { service { name = kubernetes_service_v1.orders_svc.metadata[0].name port { number = 5000 } } }
        }
      }
    }
  }
  depends_on = [ helm_release.lbc, kubernetes_service_v1.orders_svc ]
}
