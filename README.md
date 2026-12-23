# Terraform module for Sourcegraph executors (AWS)

This repository provides a [Terraform module](https://learn.hashicorp.com/tutorials/terraform/module-use?in=terraform/modules) to provision [Sourcegraph executor](https://sourcegraph.com/docs/admin/executors) compute resources on AWS. If you are installing executors for the first time, [follow our complete setup guide](https://sourcegraph.com/docs/admin/executors/deploy_executors).

![Infrastructure overview](https://raw.githubusercontent.com/sourcegraph/terraform-aws-executors/master/images/infrastructure.png)

This repository provides four submodules:

1. The [executors module](https://registry.terraform.io/modules/sourcegraph/executors/aws/7.3.0/submodules/executors) provisions compute resources for executors.
2. The [docker-mirror module](https://registry.terraform.io/modules/sourcegraph/executors/aws/7.3.0/submodules/docker-mirror) provisions a Docker registry pull-through cache.
3. The [networking module](https://registry.terraform.io/modules/sourcegraph/executors/aws/7.3.0/submodules/networking) provisions a network to be shared by the executor and Docker registry resources.
4. The [credentials module](https://registry.terraform.io/modules/sourcegraph/executors/aws/7.3.0/submodules/credentials) provisions credentials required by the Sourcegraph instance to enable observability and auto-scaling of executors.

The [multiple-executors example](https://github.com/sourcegraph/terraform-aws-executors/blob/v7.3.0/examples/multiple-executors) uses the submodule directly to provision multiple executor resource groups performing different types of work. Follow this example if you are:


1. Provisioning executors for use with multiple features (e.g., both [auto-indexing](https://sourcegraph.com/docs/code_intelligence/explanations/auto_indexing) and [server-side batch changes](https://sourcegraph.com/docs/batch_changes/explanations/server_side)), or
2. Provisioning resources for multiple Sourcegraph instances (e.g., test, prod)

This repository also provides a [root module](https://registry.terraform.io/modules/sourcegraph/executors/aws/7.3.0) combining the executors, network, and docker-mirror resources into an easier to use package. To use an existing subnet, set `deploy_network = false` and `subnet_id`; to use an existing Docker mirror, or none, set `deploy_docker_mirror = false` and optionally `docker_registry_mirror`.

The [single-executor example](https://github.com/sourcegraph/terraform-aws-executors/blob/v7.3.0/examples/single-executor) uses the root module to provision a single executor type. Follow this example if you are deploying to a single Sourcegraph instance and using a single executors-backed feature.

## Requirements

- [Terraform](https://www.terraform.io/)
  - Sourcegraph v4.2.0 to 8.1.0: `>= 1.1.0, < 2.0.0`
  - Sourcegraph v8.2.0 and above: `>= 1.2.0, < 2.0.0`
- [hashicorp/aws](https://registry.terraform.io/providers/hashicorp/aws)
  - Sourcegraph v8.2.x and below: `>= 5.0, < 7.0`
  - Sourcegraph v8.3.0 and above: `>= 6.33.0, < 7.0`

## Setup

Please follow our [setup guide](https://sourcegraph.com/docs/admin/executors/deploy_executors_terraform) on how to deploy
executors using Terraform.

### Machine types

The default `executor_machine_type` is `m8i.2xlarge` (8 vCPU, 32 GB), running 2 jobs at a time (`executor_maximum_num_jobs`). To run more jobs at once, raise `executor_max_replicas`.

Firecracker (`executor_use_firecracker`, the default) needs KVM. Use either:

- A bare metal type, such as `c5n.metal`
- A virtual type that supports [nested virtualization](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/amazon-ec2-nested-virtualization.html), such as the default `m8i.2xlarge`, or `m7i.2xlarge` or `c8i.4xlarge` (Intel C7i, M7i, R7i, C8i, M8i, R8i, and their variants). The module enables nested virtualization on the launch template for virtual types, and fails the plan for other virtual types. This lookup needs `ec2:DescribeInstanceTypes`

The plan also fails when the machine type is not offered in the subnet's availability zone, or is not x86_64 (the executor AMI's architecture), instead of leaving an autoscaling group that can't launch instances. The error lists the x86_64 instance type families offered in that zone, only those that support nested virtualization for Firecracker on a virtual type. These checks need `ec2:DescribeInstanceTypes`, `ec2:DescribeInstanceTypeOfferings`, and `ec2:DescribeSubnets`

### Custom Security Group

By default, the Terraform module will create two security groups. One for the Docker Mirror and the other for
the Launch Template. To provide a custom security group instead, set the variable `security_group_id` with
the ID of the security group.

If a custom security group is provided, the following rules need to be set

* Allows ingress access on the specified SSH CIDR range (defaults to `10.0.0.0/16`)
* Allows ingress access to the Docker Registry on the specified HTTP CIDR range (defaults to `10.0.0.0/16`)
* Allows all outgoing network traffic

### Minimum IAM Permissions

`examples/iam-policy/iam-policy.json` is an example IAM policy with the permissions Terraform needs to deploy, update, and destroy every module in this repository, with every optional feature turned on: autoscaling, NAT, the credentials module, customer-managed KMS keys, and Firecracker on virtual instance types. Remove the statements for features you do not use. It is not scoped to resource ARNs, because resource names change with `resource_prefix` and `randomize_resource_names`.

## Compatibility with Sourcegraph

The **major** and **minor** versions both need to match the Sourcegraph version the executors are talking to. Each module version provisions the executor AMI built for the Sourcegraph version of the same number, so the patch version is best matched too; it is not required.
For example:

| **Sourcegraph version** | **Terraform module version** |
| ----------------------- | ---------------------------- |
| 8.1.0                   | 8.1.\*                       |
| 8.1.2                   | 8.1.\*                       |
| 8.2.0                   | 8.2.\*                       |
