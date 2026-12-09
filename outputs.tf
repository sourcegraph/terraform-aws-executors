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
