# Tailnet settings (roadmap #92, docs/SPEC.md "Tailscale: serenity and the tailnet in
# OpenTofu"). Device logins stay one-time steps on each device (`sudo tailscale up`).

locals {
  # Tag for always-on servers (placidity). Tagged devices are owned by the tailnet,
  # not a user; a re-login needs `tailscale up --advertise-tags=tag:server`.
  server_tag = "tag:server"

  # The whole tailnet policy file. Rules:
  # - my devices reach each other on every port;
  # - my devices reach servers on SSH only (add a port here per new service);
  # - servers reach nothing: placidity runs an agent with broad rights.
  # No `ssh` section: Tailscale SSH stays off, OpenSSH with keys is the only way in.
  tailnet_policy = {
    tagOwners = {
      (local.server_tag) = ["autogroup:admin"]
    }
    grants = [
      {
        src = ["autogroup:member"]
        dst = ["autogroup:self"]
        ip  = ["*"]
      },
      {
        src = ["autogroup:member"]
        dst = [local.server_tag]
        ip  = ["tcp:22"]
      },
    ]
  }
}

# Tailnet policy file (access rules). Replaces the policy edited in the admin console:
# change rules here, not there; the next apply overwrites console edits.
resource "tailscale_acl" "tailnet" {
  acl                        = jsonencode(local.tailnet_policy)
  overwrite_existing_content = true
}

# MagicDNS: `<host>.<tailnet>.ts.net` names; serenity sends only `*.ts.net` to it
# (nix-darwin `services.tailscale`, /etc/resolver/ts.net).
resource "tailscale_dns_preferences" "tailnet" {
  magic_dns = true
}

# placidity, joined at install with `sudo tailscale up` (docs/usage/placidity.md).
data "tailscale_device" "placidity" {
  hostname = "placidity"
}

# placidity is a server: tag it so the policy limits what it can reach.
# The tag owner must exist first, hence the dependency on the policy.
resource "tailscale_device_tags" "placidity" {
  device_id = data.tailscale_device.placidity.node_id
  tags      = [local.server_tag]

  depends_on = [tailscale_acl.tailnet]
}

# An always-on server must not drop out of the tailnet when its key expires (180 days).
resource "tailscale_device_key" "placidity" {
  device_id           = data.tailscale_device.placidity.node_id
  key_expiry_disabled = true
}
