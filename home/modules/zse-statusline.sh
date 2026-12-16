#!/usr/bin/env bash
# Claude Code status line (SPEC row 75): the AWS profile of the zse session,
# then the session's own resources (SPEC #78 part 1b).
# Claude passes a JSON object on stdin; this line does not need it.
# Read-only: no AWS call, no credentials. Values come from the AWS config file,
# cached per profile.
#
# Profiles: in a zse session from its registry (`aws_profile=`, comma-separated),
# as aws-mcp reads them, so `zse aws NAME …` shows here at the next refresh;
# else ZSE_AWS_PROFILES (space-separated, set by zse when the pane started).
#
# Look: the AWS logo on AWS orange, then a badge. The badge background is
# the account group (dev green, testing light yellow, preprod gold, prod red
# with PROD, platform purple with PLATFORM, unknown grey); the underline is
# the role (read none, write single, admin double); a shield marks "careful"
# accounts that are not for a default login. Groups: ZSE_AWS_GROUPS rules
# from the work file, ZSE_AWS_PROD_RE, then general name rules (`-prod`,
# `-preprod`, `-testing`, `-dev`). With several profiles, the riskiest shows,
# then `+N`.
# Env: ZELLIJ_SESSION_NAME, XDG_STATE_HOME (default ~/.local/state),
#      AWS_CONFIG_FILE (default ~/.aws/config), ZSE_CACHE (default ~/.cache/zse),
#      ZSE_AWS_READ_SUFFIX, ZSE_AWS_PROD_RE, ZSE_AWS_GROUPS, ZSE_AWS_CAREFUL,
#      ZSE_AWS_CAREFUL_EXCEPT, ZSE_MEM_WARN_MB, ZSE_MEM_HIGH_MB (env first,
#      then the work file ZSE_WORK_CONFIG, default ~/.config/zse/work.zsh),
#      ZSE_METRICS_DIR (default $XDG_STATE_HOME/zse/metrics), ZSE_JQ (jq),
#      ZSE_NOW (a fixed clock, tests), NO_COLOR.
#
# Resources: `󰍛 1.4G · cpu 7% · mcp 3` for ZELLIJ_SESSION_NAME from the last
# line of the zse agent's res-<YYYY-MM>.jsonl (one tail, one jq; no ps).
# The memory part is amber above ZSE_MEM_WARN_MB, red above ZSE_MEM_HIGH_MB.
# Nothing when the line is older than 15 min, outside Zellij, or the session
# is not in the line.

set -uo pipefail
cat >/dev/null 2>&1 || true

# A scalar from the zse work file (zsh), without running zsh: the last
# `NAME=value` line, quotes removed. The environment wins.
work=${ZSE_WORK_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/zse/work.zsh}
work_var() {
  [[ -r $work ]] || return 0
  sed -n "s/^[[:space:]]*\(typeset -g[[:space:]]*\)\{0,1\}$1=//p" "$work" | tail -n 1 |
    sed "s/^'\(.*\)'\$/\1/; s/^\"\(.*\)\"\$/\1/"
}

# res → the resources part (may be empty).
resources() {
  local name=${ZELLIJ_SESSION_NAME:-} now dir f line at rss cpu mcp warn high mem col
  [[ -n $name ]] || return 0
  now=${ZSE_NOW:-$(date +%s)}
  dir=${ZSE_METRICS_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/metrics}
  f=$dir/res-$(TZ=UTC printf '%(%Y-%m)T' "$now").jsonl
  [[ -r $f ]] || return 0
  line=$(tail -n 1 "$f" | "${ZSE_JQ:-jq}" -r --arg n "$name" \
    '[(.at // 0), (first(.sessions[]? | select(.name == $n)) | (.rss_mb // 0), (.cpu // 0 | round), (.mcp_n // 0))]
     | map(tostring) | join(" ")' 2>/dev/null) || return 0
  read -r at rss cpu mcp <<<"$line"
  [[ $at =~ ^[0-9]+$ && $rss =~ ^[0-9]+$ ]] || return 0
  ((now - at <= 900)) || return 0
  # MiB below 1 GiB, else GiB with one decimal (integers: no locale).
  if ((rss < 1024)); then
    mem="${rss}M"
  else
    local t=$(((rss * 10 + 512) / 1024))
    mem="$((t / 10)).$((t % 10))G"
  fi
  warn=${ZSE_MEM_WARN_MB:-$(work_var ZSE_MEM_WARN_MB)} high=${ZSE_MEM_HIGH_MB:-$(work_var ZSE_MEM_HIGH_MB)}
  [[ $warn =~ ^[0-9]+$ ]] || warn=1500
  [[ $high =~ ^[0-9]+$ ]] || high=3000
  col=$'\e[2m'
  if ((rss > high)); then
    col=$'\e[22;1;38;2;255;95;95m'
  elif ((rss > warn)); then
    col=$'\e[22;1;38;2;255;175;0m'
  fi
  local d=$'\e[2m' o=$'\e[0m'
  [[ -n ${NO_COLOR:-} ]] && col='' d='' o=''
  # nf-md-memory as bytes: works under the C locale.
  res="${col}"$'\xf3\xb0\x8d\x9b'" ${mem}${o}${d} · cpu ${cpu}%"
  [[ $mcp =~ ^[0-9]+$ ]] && ((mcp > 0)) && res+=" · mcp $mcp"
  res+=$o
}
res=''
resources

list=${ZSE_AWS_PROFILES:-}
reg=${XDG_STATE_HOME:-$HOME/.local/state}/zse/sessions/${ZELLIJ_SESSION_NAME:-}
if [[ -n ${ZELLIJ_SESSION_NAME:-} && -r $reg ]] && grep -q '^aws_profile=' "$reg"; then
  list=$(sed -n 's/^aws_profile=//p' "$reg" | head -n 1)
fi
read -ra profiles <<<"${list//,/ }"
# No AWS profile: only the resources.
((${#profiles[@]})) || {
  [[ -n $res ]] && printf '%s\n' "$res"
  exit 0
}

read_suffix=${ZSE_AWS_READ_SUFFIX:-$(work_var ZSE_AWS_READ_SUFFIX)}
read_suffix=${read_suffix:-core-admin-read}
# Account groups. Work-file rules first (`ERE=group`, separated by `;`, for
# example `^(root|iam)$=platform; ^experiments-=dev`), then ZSE_AWS_PROD_RE
# (prod), then the general name rules below. No match: unknown.
groups_rules=${ZSE_AWS_GROUPS-$(work_var ZSE_AWS_GROUPS)}
prod_re=${ZSE_AWS_PROD_RE-$(work_var ZSE_AWS_PROD_RE)}
# "Careful" accounts (not for a default login): prod and platform, plus
# ZSE_AWS_CAREFUL, minus ZSE_AWS_CAREFUL_EXCEPT (EREs on the account name).
careful_re=${ZSE_AWS_CAREFUL-$(work_var ZSE_AWS_CAREFUL)}
except_re=${ZSE_AWS_CAREFUL_EXCEPT-$(work_var ZSE_AWS_CAREFUL_EXCEPT)}

matches() { [[ -n $2 ]] && grep -Eq -- "$2" <<<"$1" 2>/dev/null; }

# group ACCOUNT → dev | testing | preprod | prod | platform | unknown
group() {
  local a=$1 rule re g
  local IFS=';'
  for rule in $groups_rules; do
    rule=${rule#"${rule%%[![:space:]]*}"}
    rule=${rule%"${rule##*[![:space:]]}"}
    [[ $rule == *=* ]] || continue
    re=${rule%=*} g=${rule##*=}
    if matches "$a" "$re"; then
      echo "$g"
      return
    fi
  done
  if matches "$a" "$prod_re"; then echo prod; return; fi
  case $a in
    *-preprod | *-preprod-[0-9]* | *-stg | *-staging) echo preprod ;;
    prod | *-prod | *-prod-[0-9]*) echo prod ;;
    *-testing | *-testing-* | *-test | *-int | *-integration) echo testing ;;
    dev | *-dev | *-dev-* | *-devcluster | *-devcluster-* | *-sandbox*) echo dev ;;
    *) echo unknown ;;
  esac
}

# role ROLE → read | write | admin
role_kind() {
  case $1 in
    *."$read_suffix" | "$read_suffix" | *-read | *reader | *readonly | *read-only) echo read ;;
    admin | *-admin | admin-*) echo admin ;;
    *) echo write ;;
  esac
}

careful() {
  local a=$1 g=$2
  matches "$a" "$except_re" && return 1
  [[ $g == prod || $g == platform ]] && return 0
  matches "$a" "$careful_re"
}

# Risk, to pick the profile to show: group first, then the role.
risk() {
  local a=${1%%.*} r='' g k
  [[ $1 == *.* ]] && r=${1#*.}
  g=$(group "$a") k=$(role_kind "$r")
  local -A gr=([dev]=1 [testing]=2 [unknown]=2 [preprod]=3 [prod]=4 [platform]=4)
  local -A kr=([read]=0 [write]=1 [admin]=2)
  echo $((${gr[$g]:-2} * 10 + ${kr[$k]:-1}))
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
grp=$(group "$name") kind=$(role_kind "$role")
# Background and text colour per group (24-bit).
case $grp in
  dev) bg='127;169;138' fg='16;32;24' ;;
  testing) bg='233;220;140' fg='32;28;8' ;;
  preprod) bg='212;160;23' fg='24;18;0' ;;
  prod) bg='200;50;50' fg='255;255;255' ;;
  platform) bg='138;79;208' fg='255;255;255' ;;
  *) bg='107;112;120' fg='255;255;255' ;;
esac
badge=$'\e[1;38;2;'$fg$';48;2;'$bg'm'
# Role: read no underline, write single, admin double (4:2).
case $kind in
  write) badge+=$'\e[4m' ;;
  admin) badge+=$'\e[4:2m' ;;
esac
# The AWS logo on AWS orange, text in squid ink.
logo=$'\e[38;2;35;47;62;48;2;255;153;0m'
icon=$'\xee\x9e\xad' shield=$'\xf3\xb0\xa6\x9d' # nf-dev-aws, nf-md-shield_lock
if [[ -n ${NO_COLOR:-} ]]; then
  dim='' off='' badge='' logo=''
fi
label=''
careful "$name" "$grp" && label+="$shield "
case $grp in
  prod) label+="PROD · " ;;
  platform) label+="PLATFORM · " ;;
esac
label+=$name
[[ -n $role ]] && label+=" · $role"
out="$logo $icon $off$badge $label $off"
[[ -n $account ]] && out+=" ${dim}$account${off}"
home=${AWS_REGION:-${AWS_DEFAULT_REGION:-$default_region}}
if [[ -n $region && $region != "$home" ]]; then
  [[ -n $account ]] && out+=" ${dim}·${off}"
  out+=" $region"
fi

((${#profiles[@]} > 1)) && out+=" ${dim}+$((${#profiles[@]} - 1))${off}"
[[ -n $res ]] && out+="  $res"
printf '%s\n' "$out"
