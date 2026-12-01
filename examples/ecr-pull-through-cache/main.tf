locals {
  region                   = "us-west-2"
  availability_zone        = "us-west-2a"
  sourcegraph_external_url = "https://sourcegraph.example.com"

  # Images are pulled as <registry>/docker-hub/<Docker Hub repository>:<tag>.
  ecr_registry      = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${local.region}.amazonaws.com"
  ecr_prefix        = "docker-hub"
  ecr_rotation_name = "sourcegraph-executors-ecr-token-rotation"
}

data "aws_caller_identity" "current" {}

# No Docker mirror: Firecracker VMs pull from ECR directly, with the token the
# Lambda below keeps fresh.
module "executors" {
  source  = "sourcegraph/executors/aws"
  version = "7.3.0" # LATEST

  deploy_docker_mirror                         = false
  availability_zone                            = local.availability_zone
  executor_instance_tag                        = "prod"
  executor_sourcegraph_external_url            = local.sourcegraph_external_url
  executor_sourcegraph_executor_proxy_password = "hunter2hunter2hunter2"
  executor_queue_names                         = ["batches", "codeintel"]
  executor_metrics_environment_label           = "prod"
  executor_use_firecracker                     = true
  randomize_resource_names                     = true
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

# Settings for the repositories ECR creates on the first pull of each image.
resource "aws_ecr_repository_creation_template" "docker_hub" {
  prefix               = local.ecr_prefix
  applied_for          = ["PULL_THROUGH_CACHE"]
  image_tag_mutability = "MUTABLE"
}

# ECR tokens expire after 12 hours, and Docker in Firecracker VMs only accepts
# static credentials. This Lambda writes a fresh token into Sourcegraph's global
# DOCKER_AUTH_CONFIG executor secret every 6 hours.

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
  schedule_expression = "rate(6 hours)"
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

output "ecr_docker_hub_prefix" {
  value       = "${local.ecr_registry}/${local.ecr_prefix}"
  description = "Prefix for Docker Hub images pulled through ECR, eg. <prefix>/library/alpine:3 or <prefix>/sourcegraph/src-cli."
}
