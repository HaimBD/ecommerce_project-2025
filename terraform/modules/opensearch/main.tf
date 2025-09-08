data "aws_caller_identity" "current" {}
resource "aws_opensearch_domain" "this" { domain_name=var.domain_name
    engine_version="OpenSearch_2.13"
    cluster_config
    {
        instance_type="t3.small.search"
        instance_count=2 zone_awareness_enabled=true
        }
     ebs_options
     { ebs_enabled=true volume_size=20
         volume_type="gp3"
      }
  access_policies = jsonencode({ Version="2012-10-17", Statement=[{ Effect="Allow", Principal="*", Action="es:*", Resource="arn:aws:es:${var.region}:${data.aws_caller_identity.current.account_id}:domain/${var.domain_name}/*", Condition={ IpAddress = { "aws:SourceIp" = [ var.trusted_cidr ] } } }] }) }
output "endpoint" { value = aws_opensearch_domain.this.endpoint }
