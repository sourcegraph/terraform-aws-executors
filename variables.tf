variable "availability_zone" {
  type        = string
  default     = ""
  description = "The availability zone for the subnet this module creates. Ignored when deploy_network is false. Empty lets AWS choose."
}

variable "deploy_network" {
  type        = bool
  default     = true
  description = "Whether to create a VPC and subnet for the executors and Docker mirror. Set to false to run them in subnet_id instead."
}

variable "subnet_id" {
  type        = string
  default     = ""
  description = "The existing subnet to run the executors and Docker mirror in when deploy_network is false; setting it with deploy_network = true fails the plan. It can come from a resource in the same configuration. Its route table must give the instances internet access; private_networking then only decides whether they get public IPs."
}

variable "docker_registry_mirror" {
  type        = string
  default     = ""
  description = "The URL of an existing Docker registry mirror, such as http://10.0.1.4:5000, for the executors to use. Only used when deploy_docker_mirror is false; setting it with deploy_docker_mirror = true fails the plan. The mirror must allow port 5000 from the executors' subnet."
}

variable "deploy_docker_mirror" {
  type        = bool
  default     = true
  description = "Whether to deploy the Docker registry mirror and point the executors at it. Set to false when executors should use docker_registry_mirror, or pull straight from the public registries."
}

variable "docker_mirror_machine_ami" {
  type        = string
  default     = ""
  description = "AMI for the EC2 instance to use. Must be in the same availability zone. Leave empty to use latest compatible with the Sourcegraph version."
}

variable "docker_mirror_machine_type" {
  type        = string
  default     = "m7i.large" // 2 vCPU, 8GB
  description = "Docker registry mirror node machine type."
}

variable "docker_mirror_boot_disk_size" {
  type        = number
  default     = 64
  description = "Docker registry mirror node disk size in GB."
}

variable "docker_mirror_disk_iops" {
  type        = number
  default     = 3000
  description = "Persistent Docker registry mirror additional IOPS."
}

variable "docker_mirror_static_ip" {
  type        = string
  default     = ""
  description = "A private IP in the executor subnet to assign to the Docker mirror. Leave empty to let AWS pick a free one."
}

variable "docker_mirror_ssh_access_cidr_range" {
  type        = string
  default     = "0.0.0.0/0"
  description = "CIDR range from where SSH access to the EC2 instance is acceptable."
}

variable "docker_mirror_http_access_cidr_range" {
  type        = string
  default     = "10.0.0.0/16"
  description = "DEPRECATED. This is not used anymore."
}

variable "executor_resource_prefix" {
  type        = string
  default     = ""
  description = "An optional prefix to add to all resources created."
}

variable "executor_machine_image" {
  type        = string
  default     = ""
  description = "Executor node machine disk image to use for creating the boot volume. Leave empty to use latest compatible with the Sourcegraph version."
}

variable "executor_machine_type" {
  type        = string
  default     = "m8i.2xlarge" // 8 vCPU, 32GB
  description = "Executor node machine type. The default matches the 8 vCPU / 32 GB shape Sourcegraph Cloud runs executors on. With use_firecracker, the type must be bare metal or support nested virtualization (Intel M7i/M8i/C7i/C8i/R7i/R8i/I7i/X8i and their -flex and -id variants); the module checks this against the EC2 API at plan time and enables nested virtualization on virtual types."
}

variable "executor_boot_disk_size" {
  type        = number
  default     = 100
  description = "Executor node gp3 root volume size in GB. The volume does not grow on its own; changing this creates a new launch template version, and new instances expand the filesystem to fill the volume at first boot."
}

variable "executor_boot_disk_iops" {
  type        = number
  default     = 3000
  description = "Executor node disk additional IOPS."
}

variable "executor_preemptible_machines" {
  type        = bool
  default     = false
  description = "Whether to use preemptible machines instead of standard machines; usually way cheaper but might be terminated at any time"
}
variable "executor_instance_tag" {
  type        = string
  description = "A label tag to add to all the executors. Can be used for filtering out the right instances in stackdriver monitoring."
}

variable "executor_ssh_access_cidr_range" {
  type        = string
  default     = "0.0.0.0/0"
  description = "CIDR range from where SSH access to the EC2 instances is acceptable."
}

variable "executor_http_access_cidr_range" {
  type        = string
  default     = "0.0.0.0/0"
  description = "DEPRECATED. This is not used anymore."
}

variable "executor_sourcegraph_external_url" {
  type        = string
  description = "The externally accessible URL of the target Sourcegraph instance."
}

variable "executor_sourcegraph_executor_proxy_password" {
  type        = string
  default     = ""
  description = "The shared password used to authenticate requests to the internal executor proxy. Either this or `executor_sourcegraph_executor_proxy_password_secret_name` is required."
  sensitive   = true
}

variable "executor_sourcegraph_executor_proxy_password_secret_name" {
  type        = string
  default     = ""
  description = "ARN of an AWS Secrets Manager secret holding the executor proxy password. Executors read its current version at boot with the instance role, so the password never enters Terraform state or instance user data. Either this or `executor_sourcegraph_executor_proxy_password` is required. The ARN must be known at plan time (a literal or a data source lookup, not a secret created in the same apply), because the IAM policy that grants access to it is conditional on it."
}

variable "executor_sourcegraph_executor_proxy_password_secret_kms_key" {
  type        = string
  default     = ""
  description = "ARN of the customer-managed KMS key that encrypts `executor_sourcegraph_executor_proxy_password_secret_name`, if it does not use the AWS-managed `aws/secretsmanager` key. The executor role is granted `kms:Decrypt` on it."
}

variable "executor_queue_name" {
  type        = string
  default     = ""
  description = "The single queue from which the executor should dequeue jobs. Either this or `executor_queue_names` is required"
}

variable "executor_queue_names" {
  type        = list(string)
  default     = null
  description = "The multiple queues from which the executor should dequeue jobs. Either this or `executor_queue_name` is required"
}

variable "executor_maximum_runtime_per_job" {
  type        = string
  default     = "30m"
  description = "The maximum wall time that can be spent on a single job"
}

variable "executor_maximum_num_jobs" {
  type        = number
  default     = 2
  description = "The number of jobs to run concurrently per executor instance"
}

variable "executor_num_total_jobs" {
  type        = number
  default     = 1800
  description = "The maximum number of jobs that will be dequeued by the worker"
}

variable "executor_max_active_time" {
  type        = string
  default     = "2h"
  description = "The maximum time that can be spent by the worker dequeueing records to be handled"
}

variable "executor_max_diff_size" {
  type        = string
  default     = ""
  description = "The maximum size of the diff a batch change workspace may produce, such as 32MB. Empty leaves the executor default of 16MB"
}

variable "executor_firecracker_num_cpus" {
  type        = number
  default     = 4
  description = "The number of CPUs to give to each firecracker VM"
}

variable "executor_job_num_cpus" {
  type        = number
  default     = 4
  description = "The number of CPUs to allocate to each virtual machine or container"
}

variable "executor_firecracker_memory" {
  type        = string
  default     = "12GB"
  description = "The amount of memory to give to each firecracker VM"
}

variable "executor_job_memory" {
  type        = string
  default     = "12GB"
  description = "The amount of memory to allocate to each virtual machine or container"
}

variable "executor_firecracker_disk_space" {
  type        = string
  default     = "20GB"
  description = "The amount of disk space to give to each firecracker VM"
}

variable "executor_firecracker_allowed_private_destinations" {
  type = list(object({
    cidr  = string
    ports = list(number)
  }))
  default     = []
  description = "Private CIDRs and TCP ports that Firecracker VMs may reach, such as a Sourcegraph frontend on a private IP. See the executors module's firecracker_allowed_private_destinations."
}

variable "executor_use_firecracker" {
  type        = bool
  default     = true
  description = "Whether to isolate commands in virtual machines"
}

variable "executor_min_replicas" {
  type        = number
  default     = 1
  description = "The minimum number of executor instances to run in the autoscaling group."
}

variable "executor_max_replicas" {
  type        = number
  default     = 1
  description = "The maximum number of executor instances to run in the autoscaling group."
}

variable "executor_jobs_per_instance_scaling" {
  type        = number
  default     = 20
  description = "The amount of jobs a single instance should have in queue. Used for autoscaling."
}

variable "executor_metrics_environment_label" {
  type        = string
  description = "The value for environment by which to filter the custom metrics."
}

variable "private_networking" {
  type        = bool
  default     = false
  description = "If true, the executors and docker mirror will live in a private subnet and communicate with the internet through NAT."
}

variable "security_group_id" {
  type        = string
  default     = ""
  description = "If provided, the default security groups will not be created. The ID of the security group to associate the Docker Mirror network and the Launch Template network with."
}

variable "executor_docker_auth_config" {
  type        = string
  default     = ""
  description = "If provided, this docker auth config file will be used to authorize image pulls. See [Using private registries](https://sourcegraph.com/docs/self-hosted/executors/private-registries) for how to configure."
  sensitive   = true
}

variable "randomize_resource_names" {
  type        = bool
  default     = false
  description = "Use randomized names for resources. Deployments using the legacy naming convention will be updated in-place with randomized names when enabled."
}

variable "permissions_boundary_arn" {
  type        = string
  default     = ""
  description = "If not provided, there will be no permissions boundary on IAM roles and users created. The ARN of a policy to use for permissions boundaries with IAM roles and users."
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

variable "private_ca_cert_path" {
  type        = string
  default     = ""
  description = "Path to the private CA certificate file"
}
