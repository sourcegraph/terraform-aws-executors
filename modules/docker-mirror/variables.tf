variable "vpc_id" {
  type        = string
  description = "The ID of the VPC to run the instance in."
}

variable "subnet_id" {
  type        = string
  description = "The ID of the subnet within the given VPC to run the instance in."
}

variable "machine_ami" {
  type        = string
  default     = ""
  description = "AMI for the EC2 instance to use. Must be in the same availability zone. Leave empty to use latest compatible with the Sourcegraph version."
}

variable "machine_type" {
  type        = string
  default     = "m5n.large" // 2 vCPU, 8GB
  description = "Docker registry mirror node machine type."
}

variable "ami_version" {
  type        = string
  default     = ""
  description = "Specify a Sourcegraph executor ami version to use rather than pulling latest"

  validation {
    condition     = can(regex("^v?(\\d+\\.\\d+\\.\\d+(-[0-9A-Za-z-.]+)?(\\+[0-9A-Za-z-.]+)?)?$", var.ami_version))
    error_message = "The Soucegraph ami version must be valid semver."
  }
}

variable "boot_disk_size" {
  type        = number
  default     = 32
  description = "Docker registry mirror node disk size in GB."
}

variable "boot_disk_kms_key" {
  type        = string
  default     = ""
  description = "Key ARN of the customer-managed KMS key that encrypts the Docker registry mirror boot disk, such as `arn:aws:kms:us-east-1:111122223333:key/<key id>`. Aliases and alias ARNs are not supported. Leave empty to use the account's default EBS encryption key, which is the AWS-managed `aws/ebs` key unless the account sets a different default. Changing it on an existing mirror replaces the mirror instance; its cache disk is kept."
}

variable "disk_size" {
  type        = number
  default     = 64
  description = "Persistent Docker registry mirror disk size in GB."
}

variable "disk_iops" {
  type        = number
  default     = 3000
  description = "Persistent Docker registry mirror additional IOPS."
}

variable "disk_throughput" {
  type        = number
  default     = 125
  description = "Persistent Docker registry mirror disk throughput in MiB/s."
}

variable "disk_kms_key" {
  type        = string
  default     = ""
  description = "Key ARN of the customer-managed KMS key that encrypts the persistent Docker registry mirror disk, such as `arn:aws:kms:us-east-1:111122223333:key/<key id>`. Aliases and alias ARNs are not supported. Leave empty to use the account's default EBS encryption key, which is the AWS-managed `aws/ebs` key unless the account sets a different default. Changing it on an existing mirror replaces that disk, which empties the image cache."
}

variable "static_ip" {
  type        = string
  description = "The IP to statically assign to the instance. Should be internal."
}

variable "ssh_access_cidr_range" {
  type        = string
  default     = "10.0.0.0/16"
  description = "CIDR range from where SSH access to the EC2 instance is acceptable."
}

variable "http_access_cidr_range" {
  type        = string
  default     = "10.0.0.0/16"
  description = "CIDR range from where HTTP access to the Docker registry is acceptable."
}

variable "http_metrics_access_cidr_range" {
  type        = string
  default     = "0.0.0.0/0"
  description = "DEPRECATED: This is not used anymore."
}

variable "instance_tag_prefix" {
  type        = string
  description = "A label tag to add to all the machines; can be used for filtering out the right instances in stackdriver monitoring and in Prometheus instance discovery."
}

variable "assign_public_ip" {
  type        = bool
  default     = true
  description = "If false, no public IP will be associated with the executors."
}

variable "docker_mirror_access_security_group_id" {
  type        = string
  default     = ""
  description = "If provided, the default security groups will not be created. The ID of the security group to associate the Docker Mirror network with."
}

variable "resource_prefix" {
  type        = string
  default     = ""
  description = "An optional prefix to add to all resources created."
}

variable "randomize_resource_names" {
  type        = bool
  description = "Use randomized names for resources. Deployments using the legacy naming convention will be updated in-place with randomized names when enabled."
}

variable "permissions_boundary_arn" {
  type        = string
  default     = ""
  description = "If not provided, there will be no permissions boundary on IAM roles and users created. The ARN of a policy to use for permissions boundaries with IAM roles and users."
}
