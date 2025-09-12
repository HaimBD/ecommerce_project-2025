# Use the aws provider's region (var.region) and the existing
# data.aws_caller_identity.current declared in providers.tf.

# IAM role assumed via EKS Pod Identity by the EBS CSI controller
resource "aws_iam_role" "ebs_csi_pod_identity" {
  name = "${var.project}-ebs-csi-pod-id"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Effect    = "Allow",
      Principal = { Service = "pods.eks.amazonaws.com" },
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
  # tags = { Project = var.project }
}

# Attach the AWS-managed policy required by the EBS CSI driver
resource "aws_iam_role_policy_attachment" "ebs_csi_policy" {
  role       = aws_iam_role.ebs_csi_pod_identity.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

# Associate the role with the EBS CSI controller service account via Pod Identity
resource "aws_eks_pod_identity_association" "ebs_csi" {
  cluster_name    = module.eks.cluster_name
  namespace       = "kube-system"
  service_account = "ebs-csi-controller-sa"
  role_arn        = aws_iam_role.ebs_csi_pod_identity.arn

  # Ensure the cluster (and addon) exist first
  depends_on = [module.eks]
}
