locals {
  region = "us-west-2"
}

# The executor proxy password (the executors.accessToken site setting), created
# outside Terraform so it stays out of state and instance user data.
data "aws_secretsmanager_secret" "executor_proxy_password" {
  name = "sourcegraph-executor-proxy-password"
}

module "executors" {
  source = "sourcegraph/executors/aws"

  executor_instance_tag                                    = "codeintel-prod"
  executor_sourcegraph_external_url                        = "https://sourcegraph.example.com"
  executor_sourcegraph_executor_proxy_password_secret_name = data.aws_secretsmanager_secret.executor_proxy_password.arn
  executor_queue_name                                      = "codeintel"
  executor_metrics_environment_label                       = "prod"
  randomize_resource_names                                 = true
  private_networking                                       = true
}
