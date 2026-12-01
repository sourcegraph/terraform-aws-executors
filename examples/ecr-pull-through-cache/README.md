# ECR pull through cache example

This example caches Docker Hub images in an
[ECR pull through cache](https://docs.aws.amazon.com/AmazonECR/latest/userguide/pull-through-cache.html)
instead of the
[docker-mirror](https://registry.terraform.io/modules/sourcegraph/executors/aws/7.3.0/submodules/docker-mirror)
module's EC2 instance. It uses the
[root module](https://registry.terraform.io/modules/sourcegraph/executors/aws/7.3.0)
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
- `aws_ecr_repository_creation_template`: settings for the repositories ECR
  creates on each first pull
- `ecr-pullthroughcache/docker-hub` secret: the Docker Hub credentials ECR
  requires for a Docker Hub upstream
- A Lambda, run every 6 hours, that writes a fresh ECR token into the global
  `DOCKER_AUTH_CONFIG` executor secret, for both batch changes and code
  intelligence. ECR tokens expire after 12 hours, and Firecracker VMs only
  accept static credentials
- One executor fleet for the `batches` and `codeintel` queues, without a mirror

## Setup

1. `terraform apply`
2. Set the two secrets' values. They're left out of Terraform, so they stay
   out of state:

   ```sh
   aws secretsmanager put-secret-value \
     --secret-id ecr-pullthroughcache/docker-hub \
     --secret-string '{"username":"<user>","accessToken":"<access token>"}'
   aws secretsmanager put-secret-value \
     --secret-id sourcegraph-executors-ecr-token-rotation \
     --secret-string '<sourcegraph site admin access token>'
   ```

3. Run the Lambda once, instead of waiting up to 6 hours:

   ```sh
   aws lambda invoke --function-name sourcegraph-executors-ecr-token-rotation /dev/stdout
   ```

4. Point Sourcegraph's images at ECR in **Site admin > Configuration**, using
   the `ecr_docker_hub_prefix` output:

   ```json
   {
     "executors.srcCLIImage": "<ecr_docker_hub_prefix>/sourcegraph/src-cli",
     "codeIntelAutoIndexing.indexerMap": {
       "go": "<ecr_docker_hub_prefix>/sourcegraph/scip-go"
     }
   }
   ```

   `executors.batcheshelperImage` defaults to Google Artifact Registry, not
   Docker Hub, so leave it as is.

5. Use the same prefix in batch specs' `container:` images, such as
   `<ecr_docker_hub_prefix>/library/alpine:3`. Docker Hub's official images
   need the `library/` path

## Caveats

- **Images not rewritten to ECR still pull from Docker Hub**, uncached and
  subject to its rate limits
- **The Lambda owns the global `DOCKER_AUTH_CONFIG` secrets.** Executor secrets
  can't be read back, so each run replaces the whole value. Add any other
  registries' credentials to `rotate_ecr_token.py`
- **A user's or organization's own `DOCKER_AUTH_CONFIG` secret overrides the
  global one** for their batch changes, so it needs the ECR entry too
- **If the Lambda stops running, pulls fail** with authentication errors once
  the last token expires. Alarm on its CloudWatch errors
- **Don't add ECR interface VPC endpoints.** Executors block Firecracker VMs
  from TCP to `10.0.0.0/8`, so VMs reach ECR's public endpoint, through NAT
  when `private_networking` is on
- **The Lambda needs to reach Sourcegraph.** If the instance is only reachable
  from a private network, add `vpc_config` to the Lambda
- **The Terraform deploy role needs ECR, Lambda, EventBridge, and Secrets
  Manager permissions**, beyond the repo's example `iam-policy.json`
