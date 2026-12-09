output "vpc_id" {
  value       = local.vpc_id
  description = "The VPC the executors run in, such as for adding VPC endpoints."
}

output "subnet_id" {
  value       = local.subnet_id
  description = "The subnet the executors run in."
}

output "subnet_cidr" {
  value       = local.subnet_cidr
  description = "The CIDR block of the subnet the executors run in."
}

output "route_table_id" {
  value       = var.subnet_id == "" ? module.aws-networking[0].route_table_id : null
  description = "The route table of the subnet the executors run in, such as for adding gateway VPC endpoints. Null with subnet_id, since the module doesn't manage that subnet's routing."
}
