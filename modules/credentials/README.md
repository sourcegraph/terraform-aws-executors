# Credentials module

This module can be optionally used to create the IAM user policies required to configure auto-scaling of [Sourcegraph executor](https://sourcegraph.com/docs/admin/executors) in AWS.

Auto-scaling needs the Sourcegraph `worker` service to send executor queue sizes to CloudWatch with `cloudwatch:PutMetricData`. As outlined in [how to configure auto scaling](https://sourcegraph.com/docs/self-hosted/executors/deploy-executors-terraform-aws#auto-scaling), set `EXECUTOR_METRIC_AWS_NAMESPACE`, `EXECUTOR_METRIC_AWS_REGION`, and `EXECUTOR_METRIC_ENVIRONMENT_LABEL` on the `worker`, and give it AWS credentials in one of these ways.

## Sourcegraph on AWS: use the worker's role, skip this module

When `EXECUTOR_METRIC_AWS_ACCESS_KEY_ID` is not set, the `worker` uses the AWS SDK's default credentials: IRSA or EKS Pod Identity, an ECS task role, or an EC2 instance profile. Grant that role this policy, and do not use this module:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "cloudwatch:PutMetricData",
      "Resource": "*"
    }
  ]
}
```

## Sourcegraph outside AWS: use this module

Set the `worker`'s `EXECUTOR_METRIC_AWS_ACCESS_KEY_ID` and `EXECUTOR_METRIC_AWS_SECRET_ACCESS_KEY` to an access key of the IAM user this module creates.

By default, the module creates the access key, and returns it in `metric_writer_access_key_id` and `metric_writer_secret_key`. Terraform stores the secret key in plain text in the state.

To keep the secret key out of the state, set `create_access_key = false`, then create the key outside Terraform for the user named in `metric_writer_user_name`, and store it in your secret manager:

```sh
aws iam create-access-key --user-name <metric_writer_user_name>
```

Setting `create_access_key = false` on an existing deployment deletes the access key Terraform created.
