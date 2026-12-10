# Private single executor example

This is a modification of the [single executor example](https://github.com/sourcegraph/terraform-aws-executors/tree/main/examples/single-executor) that provisions executors and the Docker mirror without public IPs. They reach the internet through a NAT gateway, which `private_networking = true` turns on in the [networking module](https://github.com/sourcegraph/terraform-aws-executors/tree/main/modules/networking).
