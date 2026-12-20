terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 5.100.0"
    }
    github = {
      source  = "integrations/github"
      version = "= 6.11.1"
    }
    tailscale = {
      source  = "tailscale/tailscale"
      version = "= 0.30.0"
    }
  }

  # S3 backend — bucket created by `just setup-terraform-backend`
  backend "s3" {
    bucket         = "juliusblank-terraform-state"
    key            = "nix-configs/terraform.tfstate"
    region         = "eu-central-1"
    dynamodb_table = "juliusblank-terraform-locks"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region

  # On serenity the devShell sets AWS_PROFILE=personal-nix-configs-infra and
  # AWS_CONFIG_FILE=$HOME/.aws/config. Credentials come from the profile's
  # credential_process (1Password); in CI from the OIDC role's env vars.
}

provider "github" {
  owner = var.github_owner
  # Uses var.github_token (TF_VAR_github_token) rather than GITHUB_TOKEN to avoid
  # collision with the ephemeral Actions token GitHub injects automatically in CI.
  token = var.github_token
}

# Tailnet settings (terraform/tailscale.tf). OAuth client from 1Password
# (github_nix-configs / Tailscale OAuth nix-configs); scopes policy_file, dns,
# devices:core (tag:server). tailnet "-" = the client's own tailnet, so neither
# the tailnet name nor the account email is in the repo.
provider "tailscale" {
  oauth_client_id     = var.tailscale_oauth_client_id
  oauth_client_secret = var.tailscale_oauth_client_secret
  tailnet             = "-"
}
