output "docker_registry_mirror" {
  value       = local.docker_registry_mirror
  description = "The Docker registry mirror URL the executors use, such as http://10.0.1.4:5000, for pointing other executor fleets at the same mirror. Empty when the executors have no mirror."
}

output "vpc_id" {
  value       = local.vpc_id
  description = "The VPC the executors run in, such as for adding VPC endpoints."
}

output "subnet_id" {
  value       = local.subnet_id
  description = "The subnet the executors run in, such as for another executor fleet with deploy_network = false."
}

output "subnet_cidr" {
  value       = local.subnet_cidr
  description = "The CIDR block of the subnet the executors run in."
}
