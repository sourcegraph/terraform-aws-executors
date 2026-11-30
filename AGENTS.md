# AGENTS.md

Terraform module for provisioning Sourcegraph executors on AWS. This is
infrastructure-as-code (HCL), not an application — there is no app to run.

## Layout

- `main.tf`, `variables.tf`, `providers.tf` — root module wiring the submodules together.
- `modules/` — the submodules: `networking`, `docker-mirror`, `executors`, `credentials`.
- `examples/` — usable configurations: `single-executor`, `private-single-executor`, `multiple-executors`.
- `iam-policy.json` — example minimal IAM policy for deploy/destroy.
- `release/` — templates for files holding release-controlled values (see Conventions).
- `.buildkite/` — CI scripts (the source of truth for the commands below).

## Toolchain

Tool versions are pinned in `.tool-versions` (managed via mise or asdf):
Terraform `1.10.4`, `shfmt` `3.2.0`, `shellcheck` `0.10.0`, `github-cli` `2.65.0`.
The root module and `modules/executors` require Terraform `>= 1.2.0, < 2.0.0`;
the other submodules require `>= 1.1.0`. All require the AWS provider
`>= 5.0, < 7.0` (see each `providers.tf`).

## Commands

Run these from the repository root; they mirror the Buildkite pipeline.

```bash
# Format HCL (CI runs .buildkite/terraform-fmt.sh, which adds -check)
terraform fmt -recursive .

# Validate every module and example (sets AWS_DEFAULT_REGION=us-east-2 itself)
.buildkite/terraform-validate.sh

# Shell script formatting and linting
.buildkite/shfmt.sh        # shfmt -i 2 -ci -d .
.buildkite/shellcheck.sh   # shellcheck across all *.sh

# Check rendered files match release/templates (needs the sg CLI)
.buildkite/release-generated.sh

# Security scan (soft-fail in CI; CI-only, runs /root/.local/bin/checkov)
.buildkite/ci-checkov.sh
```

To validate a single module manually:

```bash
cd modules/executors
terraform init
terraform validate .
```

## Conventions

- Keep all HCL `terraform fmt`-clean and shell scripts `shfmt -i 2 -ci` / `shellcheck`-clean before committing.
- The module's major and minor version must match the target Sourcegraph version; keep changes consistent across the root module and all submodules.
- Files with release-controlled values (AMI name filters, Terraform Registry URLs) are rendered from `release/templates/**/*.tmpl`, currently `modules/executors/main.tf`, `modules/docker-mirror/main.tf`, and several `README.md` files. Edit the `.tmpl` and the rendered file together; CI fails if they drift. See `release/README.md`.
- `.editorconfig` defines whitespace rules — respect it.
- Do not delete `.use_mise`; CI uses it to choose mise vs. asdf for tool installation.
