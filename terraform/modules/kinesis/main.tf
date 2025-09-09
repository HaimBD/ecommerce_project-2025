resource "aws_kinesis_stream" "this" {
  name = var.stream_name

  # ON_DEMAND mode (no shard_count)
  stream_mode_details {
    stream_mode = "ON_DEMAND"
  }

  # hours; 24 is the minimum and the default
  retention_period = 24
}

