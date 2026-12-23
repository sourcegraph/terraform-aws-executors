# deploy_network added count to this module; keep existing networks.
moved {
  from = module.aws-networking
  to   = module.aws-networking[0]
}

module "aws-networking" {
  source = "./modules/networking"
  count  = var.deploy_network ? 1 : 0

  randomize_resource_names = var.randomize_resource_names
  resource_prefix          = var.executor_resource_prefix
  availability_zone        = var.availability_zone
  nat                      = var.private_networking
}

data "aws_subnet" "existing" {
  count = var.deploy_network ? 0 : 1
  id    = var.subnet_id

  lifecycle {
    precondition {
      condition     = var.subnet_id != ""
      error_message = "Set subnet_id when deploy_network is false."
    }
  }
}

locals {
  vpc_id      = var.deploy_network ? module.aws-networking[0].vpc_id : data.aws_subnet.existing[0].vpc_id
  subnet_id   = var.deploy_network ? module.aws-networking[0].subnet_id : var.subnet_id
  subnet_cidr = var.deploy_network ? module.aws-networking[0].ip_cidr : data.aws_subnet.existing[0].cidr_block

  docker_registry_mirror = var.deploy_docker_mirror ? "http://${module.aws-docker-mirror[0].private_ip}:5000" : var.docker_registry_mirror
}

# deploy_docker_mirror added count to this module; keep existing mirrors.
moved {
  from = module.aws-docker-mirror
  to   = module.aws-docker-mirror[0]
}

module "aws-docker-mirror" {
  source = "./modules/docker-mirror"
  count  = var.deploy_docker_mirror ? 1 : 0

  randomize_resource_names               = var.randomize_resource_names
  resource_prefix                        = var.executor_resource_prefix
  vpc_id                                 = local.vpc_id
  subnet_id                              = local.subnet_id
  http_access_cidr_range                 = local.subnet_cidr
  machine_ami                            = var.docker_mirror_machine_ami
  machine_type                           = var.docker_mirror_machine_type
  ami_version                            = var.ami_version
  boot_disk_size                         = var.docker_mirror_boot_disk_size
  static_ip                              = var.docker_mirror_static_ip
  ssh_access_cidr_range                  = var.docker_mirror_ssh_access_cidr_range
  instance_tag_prefix                    = var.executor_instance_tag
  assign_public_ip                       = var.private_networking ? false : true
  docker_mirror_access_security_group_id = var.security_group_id
  permissions_boundary_arn               = var.permissions_boundary_arn
}

module "aws-executor" {
  source = "./modules/executors"

  randomize_resource_names                           = var.randomize_resource_names
  resource_prefix                                    = var.executor_resource_prefix
  vpc_id                                             = local.vpc_id
  subnet_id                                          = local.subnet_id
  machine_image                                      = var.executor_machine_image
  machine_type                                       = var.executor_machine_type
  ami_version                                        = var.ami_version
  boot_disk_size                                     = var.executor_boot_disk_size
  preemptible_machines                               = var.executor_preemptible_machines
  instance_tag                                       = var.executor_instance_tag
  ssh_access_cidr_range                              = var.executor_ssh_access_cidr_range
  sourcegraph_external_url                           = var.executor_sourcegraph_external_url
  sourcegraph_executor_proxy_password                = var.executor_sourcegraph_executor_proxy_password
  sourcegraph_executor_proxy_password_secret_name    = var.executor_sourcegraph_executor_proxy_password_secret_name
  sourcegraph_executor_proxy_password_secret_kms_key = var.executor_sourcegraph_executor_proxy_password_secret_kms_key
  queue_name                                         = var.executor_queue_name
  queue_names                                        = var.executor_queue_names
  use_firecracker                                    = var.executor_use_firecracker
  maximum_runtime_per_job                            = var.executor_maximum_runtime_per_job
  maximum_num_jobs                                   = var.executor_maximum_num_jobs
  num_total_jobs                                     = var.executor_num_total_jobs
  max_active_time                                    = var.executor_max_active_time
  executor_max_diff_size                             = var.executor_max_diff_size
  job_num_cpus                                       = var.executor_job_num_cpus != "" ? var.executor_job_num_cpus : var.executor_firecracker_num_cpus
  job_memory                                         = var.executor_job_memory != "" ? var.executor_job_memory : var.executor_firecracker_memory
  firecracker_disk_space                             = var.executor_firecracker_disk_space
  firecracker_allowed_private_destinations           = var.executor_firecracker_allowed_private_destinations
  min_replicas                                       = var.executor_min_replicas
  max_replicas                                       = var.executor_max_replicas
  jobs_per_instance_scaling                          = var.executor_jobs_per_instance_scaling
  metrics_environment_label                          = var.executor_metrics_environment_label
  docker_registry_mirror                             = local.docker_registry_mirror
  docker_registry_mirror_node_exporter_url           = var.deploy_docker_mirror ? "http://${module.aws-docker-mirror[0].private_ip}:9999" : ""
  assign_public_ip                                   = var.private_networking ? false : true
  metrics_access_security_group_id                   = var.security_group_id
  docker_auth_config                                 = var.executor_docker_auth_config
  permissions_boundary_arn                           = var.permissions_boundary_arn
  private_ca_cert_path                               = var.private_ca_cert_path
}
