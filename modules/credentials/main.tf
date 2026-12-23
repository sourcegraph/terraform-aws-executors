locals {
  prefix = var.resource_prefix != "" ? "${var.resource_prefix}-sg-" : "sg-"
}

resource "aws_iam_user" "metric_writer" {
  name = "${substr(local.prefix, 0, 14)}-metric-writer"

  permissions_boundary = var.permissions_boundary_arn != "" ? var.permissions_boundary_arn : ""
}

resource "aws_iam_user_policy" "metric_writer" {
  name = "${substr(var.resource_prefix, 0, 16)}MetricWriter"
  user = aws_iam_user.metric_writer.id

  policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "cloudwatch:PutMetricData"
      ],
      "Resource": "*"
    }
  ]
}
EOF
}

resource "aws_iam_access_key" "metric_writer" {
  count = var.create_access_key ? 1 : 0
  user  = aws_iam_user.metric_writer.name
}
