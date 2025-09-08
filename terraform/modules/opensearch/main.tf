resource "aws_opensearch_domain" "this" {
  domain_name    = var.domain_name
  engine_version = "OpenSearch_2.13"

  cluster_config {
    instance_type          = "t3.small.search"
    instance_count         = 2
    zone_awareness_enabled = true
  }

  ebs_options {
    ebs_enabled = true
    volume_type = "gp3"
    volume_size = 20
  }

  # VPC-attached: private endpoint in your VPC subnets
  vpc_options {
    subnet_ids         = var.subnet_ids
    security_group_ids = [var.sg_id]
  }

  domain_endpoint_options {
    enforce_https       = true
    tls_security_policy = "Policy-Min-TLS-1-2-2019-07"
  }

  tags = var.tags
}

# Optional: DNS record (public or private zone) pointing to the domain endpoint
resource "aws_route53_record" "opensearch" {
  count   = var.route53_zone_id != null && var.dns_name != null ? 1 : 0
  zone_id = var.route53_zone_id
  name    = var.dns_name
  type    = "CNAME"
  ttl     = 60
  records = [aws_opensearch_domain.this.endpoint]
}

output "endpoint"   { value = aws_opensearch_domain.this.endpoint }
output "domain_arn" { value = aws_opensearch_domain.this.arn }
