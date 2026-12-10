locals {
  region            = "us-west-2"
  availability_zone = "us-west-2a"
}

# The executor proxy password (the executors.accessToken site setting), created
# outside Terraform so it stays out of state and instance user data.
data "aws_secretsmanager_secret" "executor_proxy_password" {
  name = "sourcegraph-executor-proxy-password"
}

module "networking" {
  source = "sourcegraph/executors/aws//modules/networking"

  availability_zone        = local.availability_zone
  randomize_resource_names = true
}

module "docker-mirror" {
  source = "sourcegraph/executors/aws//modules/docker-mirror"

  vpc_id                   = module.networking.vpc_id
  subnet_id                = module.networking.subnet_id
  instance_tag_prefix      = "prod"
  randomize_resource_names = true
}

module "executors-codeintel" {
  source = "sourcegraph/executors/aws//modules/executors"

  vpc_id                                          = module.networking.vpc_id
  subnet_id                                       = module.networking.subnet_id
  resource_prefix                                 = "codeintel-prod"
  instance_tag                                    = "codeintel-prod"
  sourcegraph_external_url                        = "https://sourcegraph.example.com"
  sourcegraph_executor_proxy_password_secret_name = data.aws_secretsmanager_secret.executor_proxy_password.arn
  queue_name                                      = "codeintel"
  metrics_environment_label                       = "prod"
  docker_registry_mirror                          = "http://${module.docker-mirror.private_ip}:5000"
  #   docker_registry_mirror_node_exporter_url = "http://${module.docker-mirror.private_ip}:9999"
  randomize_resource_names = true
}

module "executors-batches" {
  source = "sourcegraph/executors/aws//modules/executors"

  vpc_id                                          = module.networking.vpc_id
  subnet_id                                       = module.networking.subnet_id
  resource_prefix                                 = "batches-prod"
  instance_tag                                    = "batches-prod"
  sourcegraph_external_url                        = "https://sourcegraph.example.com"
  sourcegraph_executor_proxy_password_secret_name = data.aws_secretsmanager_secret.executor_proxy_password.arn
  queue_name                                      = "batches"
  metrics_environment_label                       = "prod"
  docker_registry_mirror                          = "http://${module.docker-mirror.private_ip}:5000"
  #   docker_registry_mirror_node_exporter_url = "http://${module.docker-mirror.private_ip}:9999"
  randomize_resource_names = true
}
