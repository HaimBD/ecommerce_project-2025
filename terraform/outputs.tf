output "db_endpoint" { value = module.rds.endpoint }
output "opensearch_endpoint" { value = module.opensearch.endpoint }
output "kinesis_stream_name" { value = module.kinesis.stream_name }
output "backup_bucket_name" { value = aws_s3_bucket.backups.bucket }
output "ecr_repository_url" { value = aws_ecr_repository.orders.repository_url }
output "eks_cluster_name" { value = module.eks.cluster_name }
