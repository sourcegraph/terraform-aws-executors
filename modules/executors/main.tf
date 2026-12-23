locals {
  autoscaling        = var.min_replicas != var.max_replicas
  prefix             = var.resource_prefix != "" ? "${var.resource_prefix}_sourcegraph_" : "sourcegraph_"
  scaling_expression = "CEIL(queueSize / ${var.jobs_per_instance_scaling}) - instanceCount"
  queue_names        = var.queue_names != null ? join(",", sort(var.queue_names)) : ""
  // TODO: this is how the field is set in util.workerOptions when metrics are initialised.
  // Should be split into a queue/queues metric field
  metric_queue_val = var.queue_name != "" ? var.queue_name : replace(local.queue_names, ",", "_")

  # Firecracker needs KVM. Bare metal types have it; virtual types only with
  # nested virtualization enabled at launch.
  nested_virtualization = var.use_firecracker && length(regexall("\\.metal", var.machine_type)) == 0

  # Instance types offered in the subnet's availability zone, and the ones this
  # deployment can use there, to suggest when the plan fails.
  zone_instance_types   = data.aws_ec2_instance_type_offerings.zone.instance_types
  usable_instance_types = setintersection(local.zone_instance_types, data.aws_ec2_instance_types.usable.instance_types)
  usable_families       = join(", ", sort(distinct([for instance_type in local.usable_instance_types : split(".", instance_type)[0]])))

  security_group = {
    name = var.randomize_resource_names ? "${local.prefix}executors-${random_id.security_group[0].hex}" : "${var.resource_prefix}SourcegraphExecutorsMetricsAccess"
  }
  cloudwatch_log_group = {
    # The executor AMI's CloudWatch agent ships syslog to this group; the
    # boot-time startup script reconfigures the agent to this name (see
    # startup-script.sh.tpl). Multiple fleets in one account/region must not
    # share one group, so the name carries the same prefix/random suffix as the
    # other executor resources (IAM role, launch template, ASG, ...):
    #   - randomize_resource_names: unique per fleet via the random suffix
    #   - resource_prefix set:      unique per fleet via the prefix
    #   - neither:                  the legacy fixed "executors" name (single fleet)
    name = var.randomize_resource_names ? "${local.prefix}executors-${random_id.cloudwatch_log_group[0].hex}" : (var.resource_prefix != "" ? "${local.prefix}executors" : "executors")
  }
  # Without randomizing, the IAM role and instance profile keep the legacy
  # name so existing deployments see no diff.
  iam_instance_profile = {
    name = var.randomize_resource_names ? "${local.prefix}executors-${random_id.iam_instance_profile[0].hex}" : "${local.prefix}_executors"
  }
  # IAM caps role names at 64 characters. The short randomized name fits any
  # resource_prefix up to 42 characters, which covers every prefix the legacy
  # name allowed.
  iam_role = {
    name = var.randomize_resource_names ? "${var.resource_prefix != "" ? "${var.resource_prefix}-" : ""}sg-executors-${substr(random_id.iam_instance_profile[0].hex, 0, 8)}" : "${local.prefix}_executors"
  }
  launch_template = {
    name = var.randomize_resource_names ? "${local.prefix}executors-${random_id.launch_template[0].hex}" : "${local.prefix}executors"
  }
  autoscaling_group = {
    name = var.randomize_resource_names ? "${local.prefix}executors-${random_id.autoscaling_group[0].hex}" : "${local.prefix}executors"
  }
  cloudwatch_metric_alarm = {
    in = {
      name = var.randomize_resource_names && local.autoscaling ? "${local.prefix}executors-${random_id.cloudwatch_metric_alarm_in[0].hex}" : "${local.prefix}executor_queue_scale_in_trigger"
    }
    out = {
      name = var.randomize_resource_names && local.autoscaling ? "${local.prefix}executors-${random_id.cloudwatch_metric_alarm_out[0].hex}" : "${local.prefix}executor_queue_scale_out_trigger"
    }
  }
  autoscaling_policy = {
    out = {
      name = var.randomize_resource_names && local.autoscaling ? "${local.prefix}executors-${random_id.autoscaling_policy_out[0].hex}" : "${local.prefix}executor_queue_scale_out"
    }
    in = {
      name = var.randomize_resource_names && local.autoscaling ? "${local.prefix}executors-${random_id.autoscaling_policy_in[0].hex}" : "${local.prefix}executor_queue_scale_in"
    }
  }

  specified_version = join("-", split(".", replace(var.ami_version, "v", "")))
}

resource "aws_iam_role" "ec2-role" {
  name = local.iam_role.name
  path = "/"

  permissions_boundary = var.permissions_boundary_arn != "" ? var.permissions_boundary_arn : ""

  assume_role_policy = <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Action": "sts:AssumeRole",
            "Principal": {
               "Service": "ec2.amazonaws.com"
            },
            "Effect": "Allow",
            "Sid": ""
        }
    ]
}
EOF

  lifecycle {
    create_before_destroy = true
  }
}

resource "random_id" "iam_instance_profile" {
  count       = var.randomize_resource_names ? 1 : 0
  byte_length = 6
}

resource "aws_iam_instance_profile" "instance" {
  name = local.iam_instance_profile.name
  role = aws_iam_role.ec2-role.name

  tags = {
    Name = local.iam_instance_profile.name
  }
}

data "aws_iam_policy" "cloudwatch" {
  name = "CloudWatchAgentServerPolicy"
}

resource "aws_iam_role_policy_attachment" "cloudwatch" {
  role       = aws_iam_role.ec2-role.name
  policy_arn = data.aws_iam_policy.cloudwatch.arn

  lifecycle {
    create_before_destroy = true
  }
}

data "aws_iam_policy" "ssm" {
  name = "AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2-role.name
  policy_arn = data.aws_iam_policy.ssm.arn

  lifecycle {
    create_before_destroy = true
  }
}

# Lets the executor instance read the proxy password from Secrets Manager at
# boot, and decrypt it when the secret uses a customer-managed KMS key.
resource "aws_iam_role_policy" "secret_reader" {
  count = var.sourcegraph_executor_proxy_password_secret_name != "" ? 1 : 0
  name  = "${local.prefix}executors_secret_reader"
  role  = aws_iam_role.ec2-role.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = var.sourcegraph_executor_proxy_password_secret_name
      }],
      var.sourcegraph_executor_proxy_password_secret_kms_key == "" ? [] : [{
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = var.sourcegraph_executor_proxy_password_secret_kms_key
      }],
    )
  })

  lifecycle {
    create_before_destroy = true
  }
}

resource "random_id" "security_group" {
  count       = var.randomize_resource_names ? 1 : 0
  byte_length = 6
}

# Allow access to running instances over SSH.
resource "aws_security_group" "metrics_access" {
  name   = local.security_group.name
  vpc_id = var.vpc_id
  # If a security group has already been provided, no need to create this security group
  count = var.metrics_access_security_group_id == "" ? 1 : 0

  ingress {
    cidr_blocks = [var.ssh_access_cidr_range]
    description = "Allow SSH access"
    from_port   = 22
    protocol    = "TCP"
    to_port     = 22
  }

  # Allow all outgoing network traffic.
  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = {
    Name = local.security_group.name
  }
}

resource "random_id" "cloudwatch_log_group" {
  count       = var.randomize_resource_names ? 1 : 0
  byte_length = 6
}

resource "aws_cloudwatch_log_group" "syslogs" {
  # The executor AMI's CloudWatch agent defaults to a group literally named
  # "executors". The startup script reconfigures the agent to use this name at
  # boot, so randomized deployments get a unique, non-colliding log group.
  name              = local.cloudwatch_log_group.name
  retention_in_days = 7

  tags = {
    Name = local.cloudwatch_log_group.name
  }
}

data "aws_ami" "latest_ami" {
  count       = var.machine_image != "" ? 0 : 1
  most_recent = true
  owners      = ["185007729374"]

  filter {
    name   = "name"
    values = ["sourcegraph-executors-7-3-*"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_subnet" "executor" {
  id = var.subnet_id
}

# Checked at plan time, so a type the zone doesn't offer fails the plan instead
# of leaving an autoscaling group that never launches an instance.
data "aws_ec2_instance_type_offerings" "zone" {
  location_type = "availability-zone"

  filter {
    name   = "location"
    values = [data.aws_subnet.executor.availability_zone]
  }
}

# Instance types the executor AMI can boot on (it is x86_64 only), and, for
# Firecracker on a virtual type, that support nested virtualization.
data "aws_ec2_instance_types" "usable" {
  filter {
    name   = "processor-info.supported-architecture"
    values = ["x86_64"]
  }

  dynamic "filter" {
    for_each = local.nested_virtualization ? [1] : []
    content {
      name   = "processor-info.supported-features"
      values = ["nested-virtualization"]
    }
  }
}

data "aws_ami" "ami" {
  count       = var.ami_version == "" ? 0 : 1
  most_recent = true
  owners      = ["185007729374"]

  filter {
    name   = "name"
    values = ["sourcegraph-executors-${local.specified_version}"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "random_id" "launch_template" {
  count       = var.randomize_resource_names ? 1 : 0
  byte_length = 6
}

# Template for the instances launched by the autoscaling group.
# We always organize instances in an auto scaling group, even when autoscaling
# is not enabled. This doesn't actually auto-scale until you attach an autoscaling
# policy.
resource "aws_launch_template" "executor" {
  instance_type = var.machine_type

  dynamic "cpu_options" {
    for_each = local.nested_virtualization ? [1] : []
    content {
      nested_virtualization = "enabled"
    }
  }

  # Order of precedence: machine_image > ami_version > latest_ami
  image_id = var.machine_image != "" ? var.machine_image : var.ami_version != "" ? data.aws_ami.ami.0.image_id : data.aws_ami.latest_ami.0.image_id

  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size = var.boot_disk_size
      volume_type = "gp3"
      iops        = var.boot_disk_iops
      throughput  = var.boot_disk_throughput
      encrypted   = true
      kms_key_id  = var.boot_disk_kms_key
    }
  }

  instance_initiated_shutdown_behavior = "terminate"

  name_prefix = "${local.prefix}executor-template-"

  network_interfaces {
    associate_public_ip_address = var.assign_public_ip
    subnet_id                   = var.subnet_id
    # Attach security group.
    security_groups = [var.metrics_access_security_group_id != "" ? var.metrics_access_security_group_id : aws_security_group.metrics_access[0].id]
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  monitoring {
    enabled = true
  }

  dynamic "instance_market_options" {
    for_each = var.preemptible_machines ? [1] : []
    content {
      market_type = "spot"
      spot_options {
        spot_instance_type = "one-time"
      }
    }
  }

  iam_instance_profile {
    name = aws_iam_instance_profile.instance.name
  }

  # Render the startup script using all variables defined.
  user_data = base64encode(templatefile("${path.module}/startup-script.sh.tpl", {
    environment_variables = {
      "EXECUTOR_DOCKER_REGISTRY_MIRROR"                 = var.docker_registry_mirror
      "DOCKER_REGISTRY_NODE_EXPORTER_URL"               = var.docker_registry_mirror_node_exporter_url
      "SOURCEGRAPH_EXTERNAL_URL"                        = var.sourcegraph_external_url
      "SOURCEGRAPH_EXECUTOR_PROXY_PASSWORD"             = var.sourcegraph_executor_proxy_password
      "SOURCEGRAPH_EXECUTOR_PROXY_PASSWORD_SECRET_NAME" = var.sourcegraph_executor_proxy_password_secret_name
      "EXECUTOR_MAXIMUM_NUM_JOBS"                       = var.maximum_num_jobs
      "EXECUTOR_JOB_NUM_CPUS"                           = var.job_num_cpus != "" ? var.job_num_cpus : var.firecracker_num_cpus
      "EXECUTOR_JOB_MEMORY"                             = var.job_memory != "" ? var.job_memory : var.firecracker_memory
      "EXECUTOR_FIRECRACKER_DISK_SPACE"                 = var.firecracker_disk_space
      "EXECUTOR_QUEUE_NAME"                             = var.queue_name
      "EXECUTOR_QUEUE_NAMES"                            = local.queue_names
      "EXECUTOR_MAXIMUM_RUNTIME_PER_JOB"                = var.maximum_runtime_per_job
      "EXECUTOR_NUM_TOTAL_JOBS"                         = var.num_total_jobs
      "EXECUTOR_MAX_ACTIVE_TIME"                        = var.max_active_time
      "EXECUTOR_USE_FIRECRACKER"                        = var.use_firecracker
      "EXECUTOR_DOCKER_AUTH_CONFIG"                     = var.docker_auth_config
      "PRIVATE_CA_CERTIFICATE"                          = var.private_ca_cert_path != "" ? file(var.private_ca_cert_path) : ""
      "CLOUDWATCH_LOG_GROUP_NAME"                       = local.cloudwatch_log_group.name
    }
  }))

  update_default_version = true

  # Instances read the secret at boot, so the policy must exist before the first one starts.
  # Auto Scaling launches from the newest version as soon as it exists, so the
  # grant for a new boot disk key must exist before that version does.
  depends_on = [aws_iam_role_policy.secret_reader, aws_kms_grant.autoscaling_boot_disk]

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = (var.sourcegraph_executor_proxy_password != "") != (var.sourcegraph_executor_proxy_password_secret_name != "")
      error_message = "Set exactly one of sourcegraph_executor_proxy_password or sourcegraph_executor_proxy_password_secret_name."
    }

    precondition {
      condition     = contains(local.zone_instance_types, var.machine_type)
      error_message = "machine_type ${var.machine_type} is not offered in availability zone ${data.aws_subnet.executor.availability_zone}. x86_64 instance type families offered there${local.nested_virtualization ? " that support nested virtualization, for Firecracker" : ""}: ${local.usable_families}.${local.nested_virtualization ? " Or use a *.metal type offered there." : ""}"
    }

    precondition {
      condition     = !contains(local.zone_instance_types, var.machine_type) || contains(local.usable_instance_types, var.machine_type)
      error_message = local.nested_virtualization ? "use_firecracker needs KVM, but machine_type ${var.machine_type} is not bare metal and does not support nested virtualization. Instance type families in availability zone ${data.aws_subnet.executor.availability_zone} that support it: ${local.usable_families}. Or use a *.metal type." : "machine_type ${var.machine_type} is not x86_64, which the executor AMI needs. x86_64 instance type families in availability zone ${data.aws_subnet.executor.availability_zone}: ${local.usable_families}."
    }
  }

  tag_specifications {
    resource_type = "instance"

    tags = {
      Name = local.launch_template.name
    }
  }

  tags = {
    Name = local.launch_template.name
  }
}

resource "random_id" "autoscaling_group" {
  count       = var.randomize_resource_names ? 1 : 0
  byte_length = 6
}

data "aws_default_tags" "current" {}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

# Auto Scaling launches instances with its own service-linked role, which has
# no access to customer-managed KMS keys by default. Without this grant the
# instances fail to launch when boot_disk_kms_key is set. The grant delegates
# the key operations AWS documents for EBS encryption:
# https://docs.aws.amazon.com/autoscaling/ec2/userguide/key-policy-requirements-EBS-encryption.html
resource "aws_kms_grant" "autoscaling_boot_disk" {
  count             = var.boot_disk_kms_key == "" ? 0 : 1
  name              = "${local.prefix}executors_autoscaling_boot_disk"
  key_id            = var.boot_disk_kms_key
  grantee_principal = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"
  operations        = ["Encrypt", "Decrypt", "ReEncryptFrom", "ReEncryptTo", "GenerateDataKey", "GenerateDataKeyWithoutPlaintext", "DescribeKey", "CreateGrant"]
}

resource "aws_autoscaling_group" "autoscaler" {
  name                      = local.autoscaling_group.name
  min_size                  = var.min_replicas
  max_size                  = var.max_replicas
  vpc_zone_identifier       = [var.subnet_id]
  health_check_grace_period = 300
  enabled_metrics = [
    "GroupDesiredCapacity",
    "GroupInServiceCapacity",
    "GroupPendingCapacity",
    "GroupMinSize",
    "GroupMaxSize",
    "GroupInServiceInstances",
    "GroupPendingInstances",
    "GroupStandbyInstances",
    "GroupStandbyCapacity",
    "GroupTerminatingCapacity",
    "GroupTerminatingInstances",
    "GroupTotalCapacity",
    "GroupTotalInstances"
  ]

  # Used for metrics scraping discovery.
  tag {
    key                 = "executor_tag"
    value               = var.instance_tag
    propagate_at_launch = true
  }

  tag {
    key                 = "name"
    value               = local.autoscaling_group.name
    propagate_at_launch = true
  }

  dynamic "tag" {
    for_each = data.aws_default_tags.current.tags
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  launch_template {
    id      = aws_launch_template.executor.id
    version = "$Latest"
  }

  # The first instances launch during create, so the grant must exist first.
  depends_on = [aws_kms_grant.autoscaling_boot_disk]
}

resource "random_id" "cloudwatch_metric_alarm_out" {
  count       = local.autoscaling && var.randomize_resource_names ? 1 : 0
  byte_length = 6
}

resource "aws_cloudwatch_metric_alarm" "scale_out_alarm" {
  # Don't create this resource when autoscaling is disabled.
  count = local.autoscaling ? 1 : 0

  alarm_name                = local.cloudwatch_metric_alarm.out.name
  comparison_operator       = "GreaterThanThreshold"
  threshold                 = "0"
  evaluation_periods        = "1"
  alarm_description         = "Alarms when the executor instances are deployed with insufficient capacity."
  alarm_actions             = [aws_autoscaling_policy.scale_out[0].arn]
  datapoints_to_alarm       = 1
  insufficient_data_actions = []

  metric_query {
    id = "queueSize"

    metric {
      metric_name = "src_executors_queue_size"
      namespace   = "sourcegraph-executor"
      period      = "60"
      stat        = "Maximum"

      dimensions = {
        "environment" = var.metrics_environment_label
        "queueName"   = local.metric_queue_val
      }
    }
  }

  metric_query {
    id = "instanceCount"

    metric {
      metric_name = "GroupTotalInstances"
      namespace   = "AWS/AutoScaling"
      period      = "60"
      stat        = "Maximum"

      dimensions = {
        "AutoScalingGroupName" = local.autoscaling_group.name
      }
    }
  }

  metric_query {
    id = "utilizationMetric"

    expression  = local.scaling_expression
    label       = "The target number of instances to add to efficiently process the queue at its current size."
    return_data = "true"
  }

  tags = {
    Name = local.cloudwatch_metric_alarm.out.name
  }
}

resource "random_id" "autoscaling_policy_out" {
  count       = local.autoscaling && var.randomize_resource_names ? 1 : 0
  byte_length = 6
}

resource "aws_autoscaling_policy" "scale_out" {
  # Don't create this resource when autoscaling is disabled.
  count = local.autoscaling ? 1 : 0

  name                   = local.autoscaling_policy.out.name
  autoscaling_group_name = aws_autoscaling_group.autoscaler.name
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = 1
}

resource "random_id" "cloudwatch_metric_alarm_in" {
  count       = local.autoscaling && var.randomize_resource_names ? 1 : 0
  byte_length = 6
}

resource "aws_cloudwatch_metric_alarm" "scale_in_alarm" {
  # Don't create this resource when autoscaling is disabled.
  count = local.autoscaling ? 1 : 0

  alarm_name                = local.cloudwatch_metric_alarm.in.name
  comparison_operator       = "LessThanThreshold"
  threshold                 = "0"
  evaluation_periods        = "1"
  alarm_description         = "Alarms when the executor instances are deployed with excess capacity."
  alarm_actions             = [aws_autoscaling_policy.scale_in[0].arn]
  datapoints_to_alarm       = 1
  insufficient_data_actions = []

  metric_query {
    id = "queueSize"

    metric {
      metric_name = "src_executors_queue_size"
      namespace   = "sourcegraph-executor"
      period      = "60"
      stat        = "Maximum"

      dimensions = {
        "environment" = var.metrics_environment_label
        "queueName"   = local.metric_queue_val
      }
    }
  }

  metric_query {
    id = "instanceCount"

    metric {
      metric_name = "GroupTotalInstances"
      namespace   = "AWS/AutoScaling"
      period      = "60"
      stat        = "Maximum"

      dimensions = {
        "AutoScalingGroupName" = local.autoscaling_group.name
      }
    }
  }

  metric_query {
    id = "utilizationMetric"

    expression  = local.scaling_expression
    label       = "The target number of instances that can be removed and continue to efficiently process the queue at its current size."
    return_data = "true"
  }

  tags = {
    Name = local.cloudwatch_metric_alarm.in.name
  }
}

resource "random_id" "autoscaling_policy_in" {
  count       = local.autoscaling && var.randomize_resource_names ? 1 : 0
  byte_length = 6
}

resource "aws_autoscaling_policy" "scale_in" {
  # Don't create this resource when autoscaling is disabled.
  count = local.autoscaling ? 1 : 0

  name                   = local.autoscaling_policy.in.name
  autoscaling_group_name = aws_autoscaling_group.autoscaler.name
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = -1
}
