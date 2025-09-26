# Look up existing source stream & destination bucket by name
data "aws_kinesis_stream" "source" {
  name = var.kinesis_stream_name
}

data "aws_s3_bucket" "dest" {
  bucket = var.s3_bucket_name
}

# CloudWatch logging (optional but recommended)
resource "aws_cloudwatch_log_group" "firehose" {
  name              = "/aws/kinesisfirehose/${var.firehose_name}"
  retention_in_days = 14
}

resource "aws_cloudwatch_log_stream" "s3_delivery" {
  name           = "S3Delivery"
  log_group_name = aws_cloudwatch_log_group.firehose.name
}

# IAM trust for Firehose
data "aws_iam_policy_document" "firehose_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["firehose.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "firehose" {
  name               = "${var.firehose_name}-role"
  assume_role_policy = data.aws_iam_policy_document.firehose_assume.json
}

# IAM permissions: read from Kinesis + write to S3 + log to CW + (optional) KMS for S3 objects
data "aws_iam_policy_document" "firehose_policy" {
  statement {
    sid     = "KinesisRead"
    effect  = "Allow"
    actions = [
      "kinesis:DescribeStream",
      "kinesis:DescribeStreamSummary",
      "kinesis:GetRecords",
      "kinesis:GetShardIterator",
      "kinesis:ListShards",
      "kinesis:ListStreams"
    ]
    resources = [data.aws_kinesis_stream.source.arn]
  }

  statement {
    sid     = "S3Write"
    effect  = "Allow"
    actions = [
      "s3:AbortMultipartUpload",
      "s3:GetBucketLocation",
      "s3:GetObject",
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
      "s3:PutObject"
    ]
    resources = [
      data.aws_s3_bucket.dest.arn,
      "${data.aws_s3_bucket.dest.arn}/*"
    ]
  }

  statement {
    sid     = "CloudWatchLogs"
    effect  = "Allow"
    actions = [
      "logs:PutLogEvents",
      "logs:CreateLogStream",
      "logs:DescribeLogStreams"
    ]
    resources = ["*"]
  }

  dynamic "statement" {
    for_each = var.s3_kms_key_arn != null ? [1] : []
    content {
      sid     = "S3ObjectKms"
      effect  = "Allow"
      actions = [
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:GenerateDataKey",
        "kms:DescribeKey"
      ]
      resources = [var.s3_kms_key_arn]
    }
  }
}

resource "aws_iam_role_policy" "firehose" {
  name   = "${var.firehose_name}-inline"
  role   = aws_iam_role.firehose.id
  policy = data.aws_iam_policy_document.firehose_policy.json
}

# Firehose delivery stream: Kinesis stream -> S3
resource "aws_kinesis_firehose_delivery_stream" "this" {
  name                 = var.firehose_name
  destination          = "extended_s3"
  delivery_stream_type = "KinesisStreamAsSource"

  # Optional: encrypt the delivery stream itself
  dynamic "server_side_encryption" {
    for_each = var.delivery_stream_sse_kms_key_arn != null ? [1] : []
    content {
      enabled  = true
      key_type = "CUSTOMER_MANAGED_CMK"
      key_arn  = var.delivery_stream_sse_kms_key_arn
    }
  }

  kinesis_source_configuration {
    kinesis_stream_arn = data.aws_kinesis_stream.source.arn
    role_arn           = aws_iam_role.firehose.arn
  }

  extended_s3_configuration {
    role_arn           = aws_iam_role.firehose.arn
    bucket_arn         = data.aws_s3_bucket.dest.arn
    prefix             = var.s3_prefix
    error_output_prefix= var.error_prefix
    buffering_size     = var.buffer_size_mb
    buffering_interval = var.buffer_interval_sec
    compression_format = var.compression_format

    # SSE-KMS for objects written to S3 (if provided)
    kms_key_arn = var.s3_kms_key_arn

    cloudwatch_logging_options {
      enabled         = true
      log_group_name  = aws_cloudwatch_log_group.firehose.name
      log_stream_name = aws_cloudwatch_log_stream.s3_delivery.name
    }
  }

  tags = {
    Terraform = "true"
  }
}
