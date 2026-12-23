variable "resource_prefix" {
  type        = string
  default     = ""
  description = "An optional prefix to add to all resources created."
}

variable "permissions_boundary_arn" {
  type        = string
  default     = ""
  description = "If not provided, there will be no permissions boundary on IAM roles and users created. The ARN of a policy to use for permissions boundaries with IAM roles and users."
}

variable "create_access_key" {
  type        = bool
  default     = true
  description = "Create an access key for the metric writer user. Terraform stores its secret in plain text in the state. Set to false to keep it out of the state, and either create the key outside Terraform, or skip this module and grant cloudwatch:PutMetricData to the role of the Sourcegraph worker service."
}
