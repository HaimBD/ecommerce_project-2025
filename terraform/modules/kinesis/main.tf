resource "aws_kinesis_stream" "this" { name=var.stream_name stream_mode_details
    { stream_mode="ON_DEMAND" }
    retention_period=24
    }
output "stream_name" { value = aws_kinesis_stream.this.name }
output "stream_arn" { value = aws_kinesis_stream.this.arn }
