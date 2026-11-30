# AGENTS.md

Terraform module (HCL only, no application) for Sourcegraph executors on AWS.
`README.md` describes the modules, examples, requirements, and versioning.

This file points to sources of truth instead of copying them; keep it that way.

## Sources of truth

- Tool versions: `.tool-versions`
- Terraform and AWS provider constraints: each module's `providers.tf`
- CI checks: `.buildkite/pipeline.yaml` and the scripts it runs
- Modules and examples CI validates: `.buildkite/terraform-validate.sh`
- Release-controlled files: `release/templates/` and `release/README.md`

## Before committing

Run the `.buildkite/*.sh` scripts that `pipeline.yaml` runs, from the
repository root. `ci-checkov.sh` only runs in CI.

## Gotchas

- Files rendered from `release/templates/**/*.tmpl` must be edited in the
  `.tmpl` too, or CI's `release-generated` step fails.
- Keep changes consistent across the root module and all submodules.
