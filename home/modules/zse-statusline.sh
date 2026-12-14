#!/usr/bin/env bash
# Claude Code status line (SPEC row 75): the AWS profile of the zse session.
# Claude passes a JSON object on stdin; this line does not need it.
# Read-only: no AWS call, no credentials. Values come from the AWS config file,
# cached per profile.
#
# Profiles: in a zse session from its registry (`aws_profile=`, comma-separated),
# as aws-mcp reads them, so `zse aws NAME …` shows here at the next refresh;
# else ZSE_AWS_PROFILES (space-separated, set by zse when the pane started).
# Env: ZELLIJ_SESSION_NAME, XDG_STATE_HOME (default ~/.local/state),
#      AWS_CONFIG_FILE (default ~/.aws/config), ZSE_CACHE (default ~/.cache/zse).

set -uo pipefail
cat >/dev/null 2>&1 || true

list=${ZSE_AWS_PROFILES:-}
reg=${XDG_STATE_HOME:-$HOME/.local/state}/zse/sessions/${ZELLIJ_SESSION_NAME:-}
if [[ -n ${ZELLIJ_SESSION_NAME:-} && -r $reg ]] && grep -q '^aws_profile=' "$reg"; then
  list=$(sed -n 's/^aws_profile=//p' "$reg" | head -n 1)
fi
read -ra profiles <<<"${list//,/ }"
((${#profiles[@]})) || exit 0
profile=${profiles[0]}

config=${AWS_CONFIG_FILE:-$HOME/.aws/config}
cache_dir=${ZSE_CACHE:-$HOME/.cache/zse}/aws-profile
cache=$cache_dir/$profile

# account=<id> and region=<r> of the profile, and default_region=<r>: the
# region of [default], else the region of the profile's source_profile (the
# home region when every profile assumes a role from one IAM profile).
lookup() {
  awk -v want="profile $profile" '
    /^[ \t]*\[/ {
      sec = $0; gsub(/^[ \t]*\[[ \t]*|[ \t]*\][ \t]*$/, "", sec)
      next
    }
    {
      line = $0; sub(/[ \t]*[#;].*$/, "", line)
      n = index(line, "="); if (!n) next
      k = substr(line, 1, n - 1); v = substr(line, n + 1)
      gsub(/^[ \t]+|[ \t]+$/, "", k); gsub(/^[ \t]+|[ \t]+$/, "", v)
      if (k == "region") reg[sec] = v
      if (sec != want) next
      if (k == "source_profile") src = v
      if (k == "region") region = v
      if (k == "role_arn" && match(v, /:[0-9]{12}:/)) account = substr(v, RSTART + 1, 12)
    }
    END {
      dregion = ("default" in reg) ? reg["default"] : reg["profile " src]
      printf "account=%s\nregion=%s\ndefault_region=%s\n", account, region, dregion
    }
  ' "$config"
}

account='' region='' default_region=''
parse() {
  while IFS='=' read -r k v; do
    case $k in
      account) account=$v ;;
      region) region=$v ;;
      default_region) default_region=$v ;;
    esac
  done
}
if [[ -r $config ]]; then
  # The cache is read again when the config file is newer than it.
  if [[ ! -s $cache || $config -nt $cache ]]; then
    mkdir -p "$cache_dir" 2>/dev/null
    { lookup >"$cache.tmp" && mv -f "$cache.tmp" "$cache"; } 2>/dev/null
  fi
  if [[ -s $cache ]]; then
    parse <"$cache"
  else
    parse < <(lookup) # cache not writable
  fi
fi

name=${profile%%.*}
role=''
[[ $profile == *.* ]] && role=${profile#*.}

dim=$'\e[2m' off=$'\e[0m'
sep=" ${dim}·${off} "
out="☁ $name"
[[ -n $role ]] && out+="$sep$role"
[[ -n $account ]] && out+="$sep$account"
home=${AWS_REGION:-${AWS_DEFAULT_REGION:-$default_region}}
[[ -n $region && $region != "$home" ]] && out+="$sep$region"

((${#profiles[@]} > 1)) && out+=" ${dim}+$((${#profiles[@]} - 1))${off}"
printf '%s\n' "$out"
