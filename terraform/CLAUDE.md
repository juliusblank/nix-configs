# terraform/ — OpenTofu (HCL) conventions

This directory contains all OpenTofu infrastructure definitions:

- `state-backend.tf` — S3 state bucket and DynamoDB lock table
- `s3-backup.tf` — S3 bucket for the restic backups
- `s3-cache.tf` — S3 bucket for the nix binary cache
- `iam-user.tf` — `nix-configs-infra` IAM user and its managed policies
- `iam-ci.tf` — scoped policies on the GitHub Actions role (state, backend, IAM, backup, cache)
- `oidc.tf` — AWS OIDC provider, GitHub Actions role, Actions secrets and variables
- `github.tf` — GitHub repo settings and the `main` ruleset
- `github-labels.tf` — PR scope labels
- `tailscale.tf` — tailnet policy (access rules), MagicDNS, placidity's tag and key expiry

## Formatting

- Indentation: 2 spaces (enforced by `tofu fmt` — always run it before committing)
- Max line length: 100 characters
- Run `tofu validate` after any structural change

```bash
cd terraform && tofu fmt && tofu validate
```

## Doc comments

Every `resource`, `variable`, `output`, and `module` block must have a `#` description comment
immediately above it. Describe what it is and any non-obvious constraints or dependencies.

```hcl
# GitHub repository configuration for nix-configs.
# Manages branch protection, squash-merge enforcement, and topic tags.
resource "github_repository" "nix_configs" {
  ...
}

# ARN of the OIDC role assumed by GitHub Actions for CI jobs.
# Scoped to this repository only — no cross-repo access.
output "github_actions_role_arn" {
  ...
}
```

## Naming

- All resource, variable, output, data source, and local names use `snake_case`
- Names are purpose-bound — describe what the thing *is*, not what type it is
  - Good: `nix_cache`, `nix_configs`, `github_actions_role`
  - Bad: `bucket`, `repo`, `role`

## Variables

- Every `variable` block must have a `description`
- Use `nullable = true` when `null` is a meaningful value the caller can explicitly pass
  (a caller-supplied `null` overrides any default; use `nullable = false` to fall back to
  the default instead)
- Add a `validation` block only when:
  - Passing an invalid value would be dangerous or destructive, or
  - The set of valid values is known and constrained

```hcl
# AWS region for all resources. Must be an eu- region per data residency policy.
variable "aws_region" {
  type        = string
  default     = "eu-central-1"
  nullable    = false
  description = "AWS region for all resources."

  validation {
    condition     = startswith(var.aws_region, "eu-")
    error_message = "Only eu- regions are permitted."
  }
}
```

## Outputs

- Every `output` block must have a `description`
- Set `sensitive = true` explicitly on any output whose value is a secret — do not rely
  on Terraform inferring sensitivity from the source

## Version pinning

- **Providers**: pin to an exact version — prefer deterministic builds over ranges

  ```hcl
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 5.43.0"
    }
  }
  ```

- **Modules**: also pin to exact versions
- **Own modules**: may be used freely
- **External modules**: require thorough review before use; document the review result
  in a comment block at the call site:

  ```hcl
  # External module — reviewed 2025-04-18.
  # Verdict: safe. Only creates IAM role + trust policy; no data exfiltration risk.
  # Source: https://github.com/example/terraform-aws-oidc — pinned to v2.1.0.
  module "oidc" {
    source  = "example/oidc/aws"
    version = "= 2.1.0"
    ...
  }
  ```

## Locals

- Use `locals` to deduplicate values used more than once *and* to give complex
  expressions a readable name even if used only once
- Local names use `snake_case`

## AWS resource tagging

Every AWS resource must carry these tags with exactly these values:

```hcl
tags = {
  project     = "nix-configs"
  repo        = "juliusblank/nix-configs"
  environment = "production"
}
```

Tag keys are always lowercase.

## Resource iteration

- Use `for_each` when creating multiple instances of a resource (state is keyed by
  map key, not index — safer to add/remove entries)
- Use `count` only for simple boolean toggles: `count = var.enable_x ? 1 : 0`

## Data sources

- Prefer data sources over hardcoding IDs or ARNs
- Name data sources the same way as resources: `snake_case`, purpose-bound
- Any data source that references a resource from another project or remote state
  must be documented in `terraform/dependencies.md`

## Lifecycle rules

- `prevent_destroy = true` is **required** on all stateful production resources
  (S3 buckets, DynamoDB tables, IAM roles, etc.)
- `prevent_destroy = true` is **recommended** on stateful non-production resources
- `ignore_changes` is only permitted when a field is managed outside of OpenTofu
  (e.g. by an auto-scaling policy or an external process); always add a comment
  explaining what manages the field and why it is excluded:

  ```hcl
  lifecycle {
    ignore_changes = [
      # Managed by the auto-scaling policy — OpenTofu must not reset it on apply.
      desired_count,
    ]
  }
  ```

## IAM conventions

### Mirror rule — user permissions and CI permissions must stay in sync

`iam-user.tf` defines what the local `nix-configs-infra` user can do.
`iam-ci.tf` defines what the CI OIDC role can do.

**Whenever you add a new resource type to this module**, both need updating:

1. Add the read/describe actions for the new resource to the OIDC role's `iam-management`
   policy in `iam-ci.tf` — otherwise CI can't refresh (plan) that resource.
2. Add the same actions to `aws_iam_policy.nix_configs_infra` in `iam-user.tf` — otherwise
   local `just tf-plan` fails too.

If you only update one side, the next CI run will fail with a 403 on the resource refresh.

### Bootstrap ordering for new IAM resources

When adding a new resource that the CI OIDC role must manage (e.g. a new IAM user or policy):

1. Add both the resource definition and the OIDC role permission update in the same commit.
2. **Apply locally first** (`just tf-plan && just tf-apply`) before pushing to CI.
3. Only then will CI have the permissions it needs to plan and apply the resource itself.

Skipping step 2 causes CI to fail with 403 on the resource refresh — the role needs to be
updated (via a local apply) before it can manage the new resource.

A permission that the local user needs in order to apply a change cannot arrive in that
same change: updating `nix-configs-infra-tofu-access` is itself the step that fails. If a
new permission is needed first, put it in a **new** managed policy for the user
(`iam:CreatePolicy` + `iam:AttachUserPolicy` are allowed), like
`nix-configs-infra-backup-access`. Updating existing user policies works through
`nix-configs-infra-policy-versions` (`iam:CreatePolicyVersion` / `iam:DeletePolicyVersion`).

### Every principal that manages a bucket needs `s3:ListBucket` on it

The AWS provider checks that an `aws_s3_bucket` exists with `HeadBucket`, which needs
`s3:ListBucket` (not covered by `s3:Get*`). Without it the refresh reads the bucket as
deleted, plans to create it again and **replaces** its versioning, public access block
and lifecycle — `prevent_destroy` on the bucket does not stop that. This happened to
`juliusblank-backups` in the CI apply after #161.

**Review the plan content, not only the check status:** a PR plan that shows an
existing bucket as "will be created" or its settings as "must be replaced" must not be
merged.

### Use managed policies for IAM users, not inline policies

IAM inline user policies cap at **2048 characters** — too small for any non-trivial permission
set. Always use `aws_iam_policy` (customer-managed) + `aws_iam_user_policy_attachment`:

```hcl
resource "aws_iam_policy" "example" { ... }
resource "aws_iam_user_policy_attachment" "example" {
  user       = aws_iam_user.example.name
  policy_arn = aws_iam_policy.example.arn
}
```

Customer-managed policies allow up to 6144 characters per version.

### AWS profile

On serenity (not in CI), the devShell sets `AWS_CONFIG_FILE=$HOME/.aws/config`,
`AWS_PROFILE=personal-nix-configs-infra` and `AWS_DEFAULT_REGION`. On other hosts it sets
no AWS variables.

Credentials come from the profile's `credential_process` (1Password). The `shellHook` does
not inject AWS keys. Do not add static credential fields to the AWS config.
In CI, `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` from the OIDC role take precedence.

Recipes that call AWS or tofu need no special handling: the AWS CLI and tofu resolve the
profile themselves. Exception: restic cannot resolve `credential_process`, so the backup
recipes export the keys first with `aws configure export-credentials --profile … --format env`.

## File organisation

- One `.tf` file per concern (e.g. `oidc.tf`, `s3-cache.tf`, `github.tf`)
- Variable declarations in `variables.tf`, outputs in `outputs.tf`
- Provider and backend config in `providers.tf`
- Never commit the `tfplan` file (written by `just tf-plan`) or override files (`*.override.tf`)
- Secrets injected via `op read` in the justfile — never hardcoded in `.tf` files
