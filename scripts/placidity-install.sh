#!/usr/bin/env bash
# First install of placidity (roadmap #91) from serenity, with nixos-anywhere + disko.
# ERASES the target disk. Runbook: docs/usage/placidity.md.
#
#   scripts/placidity-install.sh <installer-ip>
#
# <installer-ip>  IP of placidity, booted from the NixOS minimal ISO, root password set
# The disk to erase is set in hosts/placidity/disko.nix (by id).
#
# Runtime secrets come from 1Password and go to /var/lib/secrets on the new system
# (--extra-files, owned by root). Nothing secret is written into the repo.
set -euo pipefail

ip="${1:-}"
if [ -z "$ip" ]; then
    echo "usage: $0 <installer-ip>" >&2
    exit 2
fi
if [ ! -f flake.nix ] || [ ! -d hosts/placidity ]; then
    echo "ERROR: run this from the root of nix-configs." >&2
    exit 1
fi
command -v op >/dev/null || { echo "ERROR: 1Password CLI (op) not found." >&2; exit 1; }

extra=$(mktemp -d)
trap 'rm -rf "$extra"' EXIT
secrets="$extra/var/lib/secrets"
mkdir -p "$secrets"
chmod 700 "$extra/var/lib/secrets"

# Copy one 1Password field into a secret file; a missing item only warns.
put_secret() {
    local ref=$1 file=$2 value
    if value=$(op read "$ref" 2>/dev/null) && [ -n "$value" ]; then
        printf '%s\n' "$value" >"$secrets/$file"
        chmod 400 "$secrets/$file"
        echo "secret: $file"
    else
        echo "WARNING: $ref not readable; $file left out (the feature stays off)." >&2
    fi
}

put_secret "op://github_nix-configs/Restic Backup Password/password" restic-password
put_secret "op://infrastructure/placidity ntfy/topic" ntfy-topic

disk=$(sed -n 's/^ *device = "\(.*\)";/\1/p' hosts/placidity/disko.nix)

echo
echo "This ERASES the disk of root@$ip ($disk) and installs .#placidity."
read -r -p "Type 'placidity' to go on: " answer
[ "$answer" = placidity ] || { echo "Stopped."; exit 1; }

nix run github:nix-community/nixos-anywhere -- \
    --flake ".#placidity" \
    --target-host "root@$ip" \
    --build-on remote \
    --generate-hardware-config nixos-generate-config ./hosts/placidity/hardware-configuration.nix \
    --extra-files "$extra"

echo
echo "Done. Next:"
echo "  1. git add hosts/placidity/hardware-configuration.nix and commit it (generated now)."
echo "  2. ssh jbl@$ip — then the one-time steps in docs/usage/placidity.md."
