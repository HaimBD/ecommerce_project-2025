#############################################
# IRSA for the Flask app (namespace: app)
#############################################

# Strip https:// from the EKS OIDC issuer to build the trust conditions
locals {
  oidc_provider_host = replace(module.eks.cluster_oidc_issuer_url, "https://", "")
}

# Ensure the namespace exists for the ServiceAccount
resource "kubernetes_namespace" "app" {
  metadata { name = "app" }
  depends_on = [module.eks]
}

# IAM trust policy: allow only the 'app/flask' SA in this cluster to assume the role
data "aws_iam_policy_document" "flask_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [module.eks.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_provider_host}:sub"
      values   = ["system:serviceaccount:app:flask"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_provider_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "flask" {
  name               = "${var.project}-flask-irsa"
  assume_role_policy = data.aws_iam_policy_document.flask_trust.json
  tags               = { Project = var.project }
}

# Least-privilege app policy:
# - Kinesis: PutRecord(s) to your stream
# - OpenSearch: SigV4 HTTP verbs against your domain (only needed if your app uses SigV4 auth to OpenSearch)
data "aws_iam_policy_document" "flask" {
  statement {
    sid    = "KinesisWrite"
    effect = "Allow"
    actions = [
      "kinesis:PutRecord",
      "kinesis:PutRecords",
      "kinesis:DescribeStream",
      "kinesis:DescribeStreamSummary"
    ]
    resources = [module.kinesis.stream_arn]
  }

  statement {
    sid    = "OpenSearchSigV4"
    effect = "Allow"
    actions = [
      "es:ESHttpGet",
      "es:ESHttpHead",
      "es:ESHttpPost",
      "es:ESHttpPut",
      "es:ESHttpDelete"
    ]
    resources = ["${module.opensearch.domain_arn}/*"]
  }
}

resource "aws_iam_policy" "flask" {
  name   = "${var.project}-flask-policy"
  policy = data.aws_iam_policy_document.flask.json
}

resource "aws_iam_role_policy_attachment" "flask" {
  role       = aws_iam_role.flask.name
  policy_arn = aws_iam_policy.flask.arn
}

# ServiceAccount that the Flask Deployment will use
resource "kubernetes_service_account" "flask" {
  metadata {
    name      = "flask"
    namespace = kubernetes_namespace.app.metadata[0].name
    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.flask.arn
    }
  }
  automount_service_account_token = true
  depends_on                      = [module.eks, kubernetes_namespace.app]
}

# Helpful outputs
output "flask_irsa_role_arn" {
  value = aws_iam_role.flask.arn
}

output "flask_service_account" {
  value = "${kubernetes_namespace.app.metadata[0].name}/${kubernetes_service_account.flask.metadata[0].name}"
}
