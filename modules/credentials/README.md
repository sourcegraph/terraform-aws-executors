# Credentials module

This module can be optionally used to create the IAM user policies required to configure auto-scaling of [Sourcegraph executor](https://sourcegraph.com/docs/admin/executors) in AWS.

Auto-scaling requires that the executor compute instances have permissions to emit CloudWatch metrics. As outlined in [how to configure auto scaling](https://sourcegraph.com/docs/self-hosted/executors/deploy-executors-terraform-aws#configuring-the-sourcegraph-instance), the Sourcegraph `worker` service must set the `EXECUTOR_METRIC_AWS_ACCESS_KEY_ID` and `EXECUTOR_METRIC_AWS_SECRET_ACCESS_KEY` environment variables to be the same as the `metric_writer_access_key_id` and `metric_writer_secret_key` values provided by running this module.
