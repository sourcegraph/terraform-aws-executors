locals {
  region                   = "us-west-2"
  sourcegraph_external_url = "https://sourcegraph.example.com"
  alert_email              = "alerts@example.com"

  # Images are pulled as <registry>/docker-hub/<Docker Hub repository>:<tag>.
  ecr_registry      = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${local.region}.amazonaws.com"
  ecr_prefix        = "docker-hub"
  ecr_rotation_name = "sourcegraph-executors-ecr-token-rotation"
}

data "aws_caller_identity" "current" {}

# The executor proxy password (the executors.accessToken site setting), created
# outside Terraform so it stays out of state and instance user data.
data "aws_secretsmanager_secret" "executor_proxy_password" {
  name = "sourcegraph-executor-proxy-password"
}

# No Docker mirror: Firecracker VMs pull from ECR directly, with the token the
# Lambda below keeps fresh.
module "executors" {
  source = "sourcegraph/executors/aws"

  deploy_docker_mirror                                     = false
  executor_instance_tag                                    = "prod"
  executor_sourcegraph_external_url                        = local.sourcegraph_external_url
  executor_sourcegraph_executor_proxy_password_secret_name = data.aws_secretsmanager_secret.executor_proxy_password.arn
  executor_queue_names                                     = ["batches", "batches-hooks", "codeintel"]
  executor_metrics_environment_label                       = "prod"
  # Firecracker VMs pull from ECR through the endpoint below.
  executor_firecracker_allowed_https_ips = [for subnet in aws_vpc_endpoint.ecr_registry.subnet_configuration : subnet.ipv4]
}

# Keep image pulls inside the VPC. With private DNS, ECR's registry hostname
# resolves to this endpoint's IP, which is pinned so the executors can allow
# their Firecracker VMs to reach it.
resource "aws_vpc_endpoint" "ecr_registry" {
  vpc_id              = module.executors.vpc_id
  service_name        = "com.amazonaws.${local.region}.ecr.dkr"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  security_group_ids  = [aws_security_group.ecr_registry_endpoint.id]
  subnet_ids          = [module.executors.subnet_id]

  subnet_configuration {
    subnet_id = module.executors.subnet_id
    ipv4      = cidrhost(module.executors.subnet_cidr, 250)
  }
}

# ECR serves image layers from S3. A gateway endpoint routes S3's public IPs
# through the VPC instead of NAT, so Firecracker VMs need no allow rule.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = module.executors.vpc_id
  service_name      = "com.amazonaws.${local.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [module.executors.route_table_id]
}

resource "aws_security_group" "ecr_registry_endpoint" {
  name   = "sourcegraph-executors-ecr-registry-endpoint"
  vpc_id = module.executors.vpc_id

  ingress {
    description = "HTTPS from the executors and their Firecracker VMs"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [module.executors.subnet_cidr]
  }
}

# ECR pull through cache for Docker Hub.

# Docker Hub upstreams require credentials. Set the value outside Terraform, so
# it stays out of state:
#   aws secretsmanager put-secret-value --secret-id ecr-pullthroughcache/docker-hub \
#     --secret-string '{"username":"<user>","accessToken":"<token>"}'
resource "aws_secretsmanager_secret" "docker_hub" {
  # ECR only accepts secrets whose name starts with ecr-pullthroughcache/.
  name = "ecr-pullthroughcache/docker-hub"
}

resource "aws_ecr_pull_through_cache_rule" "docker_hub" {
  ecr_repository_prefix = local.ecr_prefix
  upstream_registry_url = "registry-1.docker.io"
  credential_arn        = aws_secretsmanager_secret.docker_hub.arn
}

# ECR tokens expire after 12 hours, and Docker in Firecracker VMs only accepts
# static credentials. This Lambda writes a fresh token into Sourcegraph's global
# DOCKER_AUTH_CONFIG executor secret every hour, so a failing run has 11 more
# hourly runs to recover before the last token expires.

# A Sourcegraph site admin access token. Set the value outside Terraform:
#   aws secretsmanager put-secret-value --secret-id sourcegraph-executors-ecr-token-rotation \
#     --secret-string '<token>'
resource "aws_secretsmanager_secret" "sourcegraph_token" {
  name = local.ecr_rotation_name
}

resource "aws_iam_role" "rotation" {
  name = local.ecr_rotation_name
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "rotation_logs" {
  role       = aws_iam_role.rotation.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Image pulls made with the token run as this role, so it needs the pull and
# pull-through permissions, not just GetAuthorizationToken.
resource "aws_iam_role_policy" "rotation" {
  name = local.ecr_rotation_name
  role = aws_iam_role.rotation.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:BatchImportUpstreamImage",
          "ecr:CreateRepository",
          "ecr:GetDownloadUrlForLayer",
        ]
        Resource = "arn:aws:ecr:${local.region}:${data.aws_caller_identity.current.account_id}:repository/${local.ecr_prefix}/*"
      },
      {
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = aws_secretsmanager_secret.sourcegraph_token.arn
      },
    ]
  })
}

data "archive_file" "rotation" {
  type        = "zip"
  source_file = "${path.module}/rotate_ecr_token.py"
  output_path = "${path.module}/.terraform/rotate_ecr_token.zip"
}

# A failed run raises, so Lambda retries it twice (its default for scheduled
# invocations), then the alarm below emails.
resource "aws_lambda_function" "rotation" {
  function_name    = local.ecr_rotation_name
  role             = aws_iam_role.rotation.arn
  runtime          = "python3.13"
  handler          = "rotate_ecr_token.handler"
  filename         = data.archive_file.rotation.output_path
  source_code_hash = data.archive_file.rotation.output_base64sha256
  timeout          = 30

  environment {
    variables = {
      SOURCEGRAPH_URL              = local.sourcegraph_external_url
      SOURCEGRAPH_TOKEN_SECRET_ARN = aws_secretsmanager_secret.sourcegraph_token.arn
    }
  }
}

resource "aws_cloudwatch_event_rule" "rotation" {
  name                = local.ecr_rotation_name
  schedule_expression = "rate(1 hour)"
}

resource "aws_cloudwatch_event_target" "rotation" {
  rule = aws_cloudwatch_event_rule.rotation.name
  arn  = aws_lambda_function.rotation.arn
}

resource "aws_lambda_permission" "rotation" {
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.rotation.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.rotation.arn
}

# Email when a run fails, and again when it recovers. AWS emails the address a
# confirmation link first; alerts only arrive after it's clicked.
resource "aws_sns_topic" "rotation_alerts" {
  name = local.ecr_rotation_name
}

resource "aws_sns_topic_subscription" "rotation_alerts_email" {
  topic_arn = aws_sns_topic.rotation_alerts.arn
  protocol  = "email"
  endpoint  = local.alert_email
}

resource "aws_cloudwatch_metric_alarm" "rotation_errors" {
  alarm_name          = local.ecr_rotation_name
  alarm_description   = "The Lambda that refreshes Sourcegraph's ECR token for executors failed. Executor image pulls from ECR fail once the last token expires, 12 hours after the last successful run. Check the Lambda's CloudWatch logs."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.rotation.function_name }
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  alarm_actions       = [aws_sns_topic.rotation_alerts.arn]
  ok_actions          = [aws_sns_topic.rotation_alerts.arn]
}

output "ecr_docker_hub_prefix" {
  value       = "${local.ecr_registry}/${local.ecr_prefix}"
  description = "Prefix for Docker Hub images pulled through ECR, eg. <prefix>/library/alpine:3 or <prefix>/sourcegraph/src-cli."
}
