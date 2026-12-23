output "docker_registry_mirror" {
  value       = local.docker_registry_mirror
  description = "The Docker registry mirror URL the executors use, such as http://10.0.1.4:5000, for pointing other executor fleets at the same mirror. Empty when the executors have no mirror."

  # Otherwise a docker_registry_mirror without deploy_docker_mirror = false is
  # silently ignored, and the module creates its own mirror.
  precondition {
    condition     = !var.deploy_docker_mirror || var.docker_registry_mirror == ""
    error_message = "docker_registry_mirror is only used when deploy_docker_mirror is false. Set deploy_docker_mirror = false to use docker_registry_mirror, or remove docker_registry_mirror to create a new mirror."
  }
}

output "vpc_id" {
  value       = local.vpc_id
  description = "The VPC the executors run in, such as for adding VPC endpoints."
}

output "subnet_id" {
  value       = local.subnet_id
  description = "The subnet the executors run in, such as for another executor fleet with deploy_network = false."

  # Otherwise a subnet_id without deploy_network = false is silently ignored,
  # and the module creates a new VPC.
  precondition {
    condition     = !var.deploy_network || var.subnet_id == ""
    error_message = "subnet_id is only used when deploy_network is false. Set deploy_network = false to run in subnet_id, or remove subnet_id to create a new network."
  }
}

output "subnet_cidr" {
  value       = local.subnet_cidr
  description = "The CIDR block of the subnet the executors run in."
}

output "route_table_id" {
  value       = var.deploy_network ? module.aws-networking[0].route_table_id : null
  description = "The route table of the subnet the executors run in, such as for adding gateway VPC endpoints. Null when deploy_network is false, since the module doesn't manage that subnet's routing."
}
