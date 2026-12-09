#!/usr/bin/env bash

set -ex

cd "$(dirname "${BASH_SOURCE[0]}")"/..
REPO_ROOT="$(pwd)"

MODULES=(
  ./modules/networking
  ./modules/docker-mirror
  ./modules/executors
  ./modules/credentials
  .
)

# Examples source the modules from the Terraform registry, as customers do.
# Validate copies of them against this checkout instead of the last release.
EXAMPLES=(
  ./examples/single-executor
  ./examples/private-single-executor
  ./examples/multiple-executors
)

# Ensure terraform validate has a valid region
# https://github.com/hashicorp/terraform/issues/21408#issuecomment-495746582
export AWS_DEFAULT_REGION=us-east-2

for module in "${MODULES[@]}"; do
  pushd "${module}"
  terraform init
  terraform validate .
  popd
done

for example in "${EXAMPLES[@]}"; do
  copy="$(mktemp -d)"
  cp "${example}"/*.tf "${copy}"
  sed -i.bak -E "s#\"sourcegraph/executors/aws(//)?#\"${REPO_ROOT}/#" "${copy}"/*.tf
  pushd "${copy}"
  terraform init
  terraform validate .
  popd
  rm -rf "${copy}"
done
