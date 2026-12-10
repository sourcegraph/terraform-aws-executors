# ECR pull through cache example

This example caches Docker Hub images in an
[ECR pull through cache](https://docs.aws.amazon.com/AmazonECR/latest/userguide/pull-through-cache.html)
instead of the
[docker-mirror](https://registry.terraform.io/modules/sourcegraph/executors/aws/latest/submodules/docker-mirror)
module's EC2 instance. It uses the
[root module](https://registry.terraform.io/modules/sourcegraph/executors/aws/latest)
with `deploy_docker_mirror = false`.

ECR can't be set as `docker_registry_mirror`, because Docker only uses a
mirror for Docker Hub images, at the root of the mirror's host, with no
credentials. ECR serves cached images under a path prefix, and every pull needs
a token. So jobs reference the ECR images directly, and authenticate with
Sourcegraph's `DOCKER_AUTH_CONFIG` executor secret.

## What it creates

- `aws_ecr_pull_through_cache_rule`: serves
  `<account>.dkr.ecr.<region>.amazonaws.com/docker-hub/<repository>:<tag>`
  from Docker Hub, caching on first pull
- `ecr-pullthroughcache/docker-hub` secret: the Docker Hub credentials ECR
  requires for a Docker Hub upstream
- A Lambda, run every hour, that writes a fresh ECR token into the global
  `DOCKER_AUTH_CONFIG` executor secret, for both batch changes and code
  intelligence. ECR tokens expire after 12 hours, and Firecracker VMs only
  accept static credentials
- A CloudWatch alarm that emails when the Lambda fails, and when it recovers
- An ECR registry VPC interface endpoint with private DNS, so image pulls stay
  inside the VPC. Its IP is pinned, and passed to the executors as
  `executor_firecracker_allowed_https_ips`, so they let their Firecracker VMs
  reach it
- An S3 gateway endpoint on the executors' route table, for the image layers
  ECR serves from S3
- One executor fleet for all three queues, without a mirror

The two VPC endpoints are optional. Without them, executors and their
Firecracker VMs reach ECR's public endpoint and S3 through the subnet's NAT or
internet gateway, using the same token, and `executor_firecracker_allowed_https_ips`
stays empty. The endpoints keep image traffic inside the VPC and off NAT.

## Setup

1. Create the executor proxy password secret, holding the
   `executors.accessToken` site setting. The executors read it at boot, so it
   stays out of Terraform state and instance user data:

   ```sh
   aws secretsmanager create-secret \
     --name sourcegraph-executor-proxy-password \
     --secret-string '<executors.accessToken>'
   ```

2. Set `alert_email` in `main.tf`, then `terraform apply`, with the
   permissions in the module's example IAM policy plus this example's
   [iam-policy.json](iam-policy.json). `lambda:InvokeFunction` is only for
   step 5
3. Click the confirmation link AWS emails to `alert_email`; alerts only arrive
   after that
4. Set the two secrets' values. They're left out of Terraform, so they stay
   out of state:

   ```sh
   aws secretsmanager put-secret-value \
     --secret-id ecr-pullthroughcache/docker-hub \
     --secret-string '{"username":"<user>","accessToken":"<access token>"}'
   aws secretsmanager put-secret-value \
     --secret-id sourcegraph-executors-ecr-token-rotation \
     --secret-string '<sourcegraph site admin access token>'
   ```

5. Run the Lambda once, instead of waiting up to an hour:

   ```sh
   aws lambda invoke --function-name sourcegraph-executors-ecr-token-rotation /dev/stdout
   ```

6. Point Sourcegraph's images at ECR in **Site admin > Configuration**, using
   the `ecr_docker_hub_prefix` output:

   ```json
   {
     "executors.srcCLIImage": "<ecr_docker_hub_prefix>/sourcegraph/src-cli",
     "executors.batcheshelperImage": "<ecr_docker_hub_prefix>/sourcegraph/batcheshelper",
     "codeIntelAutoIndexing.indexerMap": {
       "go": "<ecr_docker_hub_prefix>/sourcegraph/scip-go"
     }
   }
   ```

   `batcheshelper` defaults to Google Artifact Registry, which ECR can't pull
   through, but the same image is published to Docker Hub.

7. Use the same prefix in batch specs' `container:` images, such as
   `<ecr_docker_hub_prefix>/library/alpine:3`. Docker Hub's official images
   need the `library/` path

## When a run fails

- The Lambda raises on any AWS or Sourcegraph error, such as an expired
  Sourcegraph access token. Lambda retries a failed scheduled run twice, a
  minute or two apart
- The alarm emails `alert_email` within the hour, and again once a run
  succeeds
- Each token lasts 12 hours, so pulls keep working through 11 more hourly
  runs. After that, jobs fail to pull images until a run succeeds; rerun them
  then

## Caveats

- **Images not rewritten to ECR still pull from Docker Hub**, uncached and
  subject to its rate limits
- **The Lambda owns the global `DOCKER_AUTH_CONFIG` secrets.** Executor secrets
  can't be read back, so each run replaces the whole value. Add any other
  registries' credentials to `rotate_ecr_token.py`
- **A user's or organization's own `DOCKER_AUTH_CONFIG` secret overrides the
  global one** for their batch changes, so it needs the ECR entry too
- **Every ECR interface endpoint in the VPC needs its IP in
  `executor_firecracker_allowed_https_ips`.** VMs use the VPC's DNS, so with
  private DNS, ECR resolves to the endpoint's private IP, and executors block
  VMs from TCP to private networks unless the IP is listed
- **The Lambda needs to reach Sourcegraph.** If the instance is only reachable
  from a private network, add `vpc_config` to the Lambda
