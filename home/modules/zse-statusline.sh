#!/usr/bin/env bash
# Claude Code status line (SPEC row 75): the AWS profile of the zse session.
# Claude passes a JSON object on stdin; this line does not need it.
# Read-only: no AWS call, no credentials. Values come from the AWS config file,
# cached per profile.
#
# Profiles: in a zse session from its registry (`aws_profile=`, comma-separated),
# as aws-mcp reads them, so `zse aws NAME …` shows here at the next refresh;
# else ZSE_AWS_PROFILES (space-separated, set by zse when the pane started).
#
# A coloured badge shows the risk: teal for a read profile (role
# ZSE_AWS_READ_SUFFIX, default core-admin-read), amber for a write profile,
# red with PROD for an account whose name matches ZSE_AWS_PROD_RE (an ERE,
# for example `prod|-prd$`; set it in the zse work file, empty: none). With
# several profiles, the one with the highest risk is shown, then `+N`.
# Env: ZELLIJ_SESSION_NAME, XDG_STATE_HOME (default ~/.local/state),
#      AWS_CONFIG_FILE (default ~/.aws/config), ZSE_CACHE (default ~/.cache/zse),
#      ZSE_AWS_READ_SUFFIX, ZSE_AWS_PROD_RE (env first, then the work file
#      ZSE_WORK_CONFIG, default ~/.config/zse/work.zsh), NO_COLOR.

set -uo pipefail
cat >/dev/null 2>&1 || true

list=${ZSE_AWS_PROFILES:-}
reg=${XDG_STATE_HOME:-$HOME/.local/state}/zse/sessions/${ZELLIJ_SESSION_NAME:-}
if [[ -n ${ZELLIJ_SESSION_NAME:-} && -r $reg ]] && grep -q '^aws_profile=' "$reg"; then
  list=$(sed -n 's/^aws_profile=//p' "$reg" | head -n 1)
fi
read -ra profiles <<<"${list//,/ }"
((${#profiles[@]})) || exit 0

# A scalar from the zse work file (zsh), without running zsh: the last
# `NAME=value` line, quotes removed. The environment wins.
work=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
work_var() {
  [[ -r $work ]] || return 0
  sed -n "s/^[[:space:]]*\(typeset -g[[:space:]]*\)\{0,1\}$1=//p" "$work" | tail -n 1 |
    sed "s/^'\(.*\)'\$/\1/; s/^\"\(.*\)\"\$/\1/"
}
read_suffix=${ZSE_AWS_READ_SUFFIX:-$(work_var ZSE_AWS_READ_SUFFIX)}
read_suffix=${read_suffix:-core-admin-read}
prod_re=${ZSE_AWS_PROD_RE-$(work_var ZSE_AWS_PROD_RE)}

# Risk of a profile: 0 read, 1 write, 2 prod read, 3 prod write.
risk() {
  local p=$1 r=0
  [[ $p == *."$read_suffix" ]] || r=1
  if [[ -n $prod_re ]] && grep -Eq -- "$prod_re" <<<"${p%%.*}" 2>/dev/null; then
    r=$((r + 2))
  fi
  echo "$r"
}
profile=${profiles[0]} level=$(risk "$profile")
for p in "${profiles[@]:1}"; do
  r=$(risk "$p")
  ((r > level)) && profile=$p level=$r
done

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
case $level in
  0) badge=$'\e[38;2;16;16;16;48;2;58;169;159m' ;;    # teal: read
  1) badge=$'\e[1;38;2;16;16;16;48;2;242;180;65m' ;;  # amber: write
  *) badge=$'\e[1;38;2;255;255;255;48;2;200;50;50m' ;; # red: prod
esac
if [[ -n ${NO_COLOR:-} ]]; then
  dim='' off='' badge=''
fi
label=" "
((level >= 2)) && label+="PROD · "
label+=$name
[[ -n $role ]] && label+=" · $role"
out="$badge $label $off"
[[ -n $account ]] && out+=" ${dim}$account${off}"
home=${AWS_REGION:-${AWS_DEFAULT_REGION:-$default_region}}
if [[ -n $region && $region != "$home" ]]; then
  [[ -n $account ]] && out+=" ${dim}·${off}"
  out+=" $region"
fi

((${#profiles[@]} > 1)) && out+=" ${dim}+$((${#profiles[@]} - 1))${off}"
printf '%s\n' "$out"
