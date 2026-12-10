locals {
  region            = "us-west-2"
  availability_zone = "us-west-2a"
}

module "networking" {
  source = "../../modules/networking"

  availability_zone        = local.availability_zone
  randomize_resource_names = true
}

module "docker-mirror" {
  source = "../../modules/docker-mirror"

  vpc_id                   = module.networking.vpc_id
  subnet_id                = module.networking.subnet_id
  instance_tag_prefix      = "prod"
  randomize_resource_names = true
}

module "executors-codeintel" {
  source = "../../modules/executors"

  vpc_id                              = module.networking.vpc_id
  subnet_id                           = module.networking.subnet_id
  resource_prefix                     = "codeintel-prod"
  instance_tag                        = "codeintel-prod"
  sourcegraph_external_url            = "https://sourcegraph.example.com"
  sourcegraph_executor_proxy_password = "hunter2"
  queue_name                          = "codeintel"
  metrics_environment_label           = "prod"
  docker_registry_mirror              = "http://${module.docker-mirror.private_ip}:5000"
  #   docker_registry_mirror_node_exporter_url = "http://${module.docker-mirror.private_ip}:9999"
  use_firecracker          = true
  randomize_resource_names = true
}

module "executors-batches" {
  source = "../../modules/executors"

  vpc_id                              = module.networking.vpc_id
  subnet_id                           = module.networking.subnet_id
  resource_prefix                     = "batches-prod"
  instance_tag                        = "batches-prod"
  sourcegraph_external_url            = "https://sourcegraph.example.com"
  sourcegraph_executor_proxy_password = "hunter2"
  queue_name                          = "batches"
  metrics_environment_label           = "prod"
  docker_registry_mirror              = "http://${module.docker-mirror.private_ip}:5000"
  #   docker_registry_mirror_node_exporter_url = "http://${module.docker-mirror.private_ip}:9999"
  use_firecracker          = true
  randomize_resource_names = true
}
