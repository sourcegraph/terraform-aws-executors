output "cloudwatch_log_group_name" {
  value       = aws_cloudwatch_log_group.syslogs.name
  description = "The name of the CloudWatch log group that the docker-mirror host ships syslog to."
}

output "private_ip" {
  value       = aws_network_interface.static.private_ip
  description = "The mirror's private IP. Point the executors at http://<private_ip>:5000."
}
