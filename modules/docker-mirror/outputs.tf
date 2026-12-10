output "cloudwatch_log_group_name" {
  value       = aws_cloudwatch_log_group.syslogs.name
  description = "The name of the CloudWatch log group that the docker-mirror host ships syslog to."
}

output "private_ip" {
  value       = aws_network_interface.static.private_ip
  description = "The mirror's private IP. Point the executors at http://<private_ip>:5000. It changes only if the mirror's network interface is replaced, such as when subnet_id changes; running executors keep the old IP until they are replaced, so run aws autoscaling start-instance-refresh on the executor autoscaling group after that apply."
}
