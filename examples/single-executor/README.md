# Single executor example

This example uses the [root module](https://registry.terraform.io/modules/sourcegraph/executors/aws/7.3.0) that provisions a network, a Docker registry mirror, and a set of resources to run _one_ type of executor. The network and mirror are optional; see `deploy_network` and `deploy_docker_mirror`. To provision more than one type of executor (multiple queues or multiple environments), see the following `multiple-executors` example.

The following variables must be supplied:

**Note**: these variables must be set in tandem with changes to the target [Sourcegraph deployment](https://sourcegraph.com/docs/admin/executors#setting-up-executors).

- `executor_sourcegraph_external_url`: The URL from which the target Sourcegraph instance is accessible from the executor instances.
- `executor_sourcegraph_executor_proxy_password_secret_name`: The ARN of an AWS Secrets Manager secret holding the shared executor password defined in Sourcegraph, so the password stays out of Terraform state and instance user data. Create the secret outside Terraform first. Its value must be the same as the `executors.accessToken` site setting described in [Setting up executors](https://sourcegraph.com/docs/admin/executors#setting-up-executors).
- `executor_queue_name`: The name of the target queue to process (e.g., `codeintel`, `batches`).
- `executor_metrics_environment_label`: The name of the target environment (e.g., `staging`, `prod`). This value must be the same as the `EXECUTOR_METRIC_ENVIRONMENT_LABEL` environment variable as described in [Configuring auto scaling](https://sourcegraph.com/docs/self-hosted/executors/deploy-executors-terraform-aws#configuring-the-sourcegraph-instance).
- `executor_instance_tag`: Compute instances are tagged by this value by the key `executor_tag`. We recommend this value take the form `{executor_queue_name}-{executor_metrics_environment_label}`. Use it to find the executor instances in monitoring, as described in [Basic Definition](https://sourcegraph.com/docs/self-hosted/executors/deploy-executors-terraform-aws#basic-definition).

All of this module's variables are defined in [variables.tf](https://github.com/sourcegraph/terraform-aws-executors/blob/v7.3.0/variables.tf).
