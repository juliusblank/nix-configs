#!/usr/bin/env bash
# Claude Code status line (SPEC row 75): the AWS profile of the zse session.
# Claude passes a JSON object on stdin; this line does not need it.
# Read-only: no AWS call, no credentials. Values come from the AWS config file,
# cached per profile, and from the zse side-car of the session.
#
# Env: ZSE_AWS_PROFILES (space-separated, set by zse in every pane),
#      AWS_CONFIG_FILE (default ~/.aws/config), ZSE_CACHE (default ~/.cache/zse),
#      ZELLIJ_SESSION_NAME (for the side-car), ZSE_NOW (tests: epoch seconds).

set -uo pipefail
cat >/dev/null 2>&1 || true

read -ra profiles <<<"${ZSE_AWS_PROFILES:-}"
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

dim=$'\e[2m' off=$'\e[0m' orange=$'\e[38;5;214m' red=$'\e[38;5;203m'
sep=" ${dim}·${off} "
out="☁ $name"
[[ -n $role ]] && out+="$sep$role"
[[ -n $account ]] && out+="$sep$account"
home=${AWS_REGION:-${AWS_DEFAULT_REGION:-$default_region}}
[[ -n $region && $region != "$home" ]] && out+="$sep$region"

# Time left, when zse recorded an expiry for this session.
side=${ZSE_CACHE:-$HOME/.cache/zse}/sessions/${ZELLIJ_SESSION_NAME:-}.env
if [[ -n ${ZELLIJ_SESSION_NAME:-} && -r $side ]]; then
  exp=$(sed -n 's/^AWS_SESSION_EXPIRATION=//p' "$side" | head -n 1)
  if [[ -n $exp ]]; then
    exp_s=$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$exp" +%s 2>/dev/null ||
      date -u -d "$exp" +%s 2>/dev/null)
    if [[ -n $exp_s ]]; then
      left=$((exp_s - ${ZSE_NOW:-$(date +%s)}))
      if ((left <= 0)); then
        out+="$sep${red}expired${off}"
      elif ((left < 900)); then
        out+="$sep${orange}$((left / 60))m left${off}"
      elif ((left < 3600)); then
        out+="$sep$((left / 60))m left"
      else
        out+="$sep$((left / 3600))h left"
      fi
    fi
  fi
fi

((${#profiles[@]} > 1)) && out+=" ${dim}+$((${#profiles[@]} - 1))${off}"
printf '%s\n' "$out"
