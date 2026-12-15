#!/usr/bin/env bash
# Unit checks for zse-statusline.sh (SPEC row 75). Fake AWS config and cache in
# a temp dir: no real profiles, no AWS call, no zse state.
# Run: bash home/modules/zse_statusline_test.sh

set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0

check() {
  if [[ $2 == "$3" ]]; then
    echo "ok   $1"
  else
    echo "FAIL $1: got '$2', want '$3'"
    fails=$((fails + 1))
  fi
}

cat >"$tmp/config" <<'EOF'
[default]
region             = eu-central-1

[profile acme-dev.core-admin-read]
source_profile = iam
region = eu-central-1
role_arn = arn:aws:iam::111122223333:role/core-admin-read
mfa_serial = arn:aws:iam::999988887777:mfa/someone

[profile acme-us.core-engineer]
region = us-east-1 ; comment
role_arn = arn:aws:iam::444455556666:role/core-engineer

[profile plain]
region = eu-central-1
EOF
cat >"$tmp/config2" <<'EOF'
[profile iam]
region = eu-west-1

[profile beta.reader]
source_profile = iam
region = eu-west-1
role_arn = arn:aws:iam::777700001111:role/reader

[profile gamma.reader]
source_profile = iam
region = eu-central-1
EOF

# Plain text: drop the colour codes.
run() {
  echo '{}' | env -i HOME="$tmp" PATH="$PATH" AWS_CONFIG_FILE="$tmp/config" \
    ZSE_CACHE="$tmp/cache" "$@" bash "$here/zse-statusline.sh" |
    sed $'s/\e\\[[0-9;]*m//g'
}

check "no profile" "$(run)" ""
check "empty profile list" "$(run ZSE_AWS_PROFILES=)" ""
check "name role account" "$(run ZSE_AWS_PROFILES=acme-dev.core-admin-read)" \
  "   acme-dev · core-admin-read  111122223333"
check "other region shown" "$(run ZSE_AWS_PROFILES=acme-us.core-engineer)" \
  "   acme-us · core-engineer  444455556666 · us-east-1"
check "no dot, no role_arn" "$(run ZSE_AWS_PROFILES=plain)" "   plain "
check "unknown profile" "$(run ZSE_AWS_PROFILES=nope.role)" "   nope · role "
check "more profiles" "$(run 'ZSE_AWS_PROFILES=acme-dev.core-admin-read beta-dev.reader')" \
  "   acme-dev · core-admin-read  111122223333 +1"
check "cache written" "$(sed -n 's/^account=//p' "$tmp/cache/aws-profile/acme-dev.core-admin-read")" \
  "111122223333"

# A newer config file replaces the cached values.
sleep 1
sed -i.bak 's/111122223333/123412341234/' "$tmp/config"
check "cache refreshed" "$(run ZSE_AWS_PROFILES=acme-dev.core-admin-read)" \
  "   acme-dev · core-admin-read  123412341234"

# A cache that cannot be written still gives the values.
check "no cache dir" "$(echo '{}' | env -i HOME="$tmp" PATH="$PATH" AWS_CONFIG_FILE="$tmp/config" \
  ZSE_CACHE=/nonexistent/zse ZSE_AWS_PROFILES=acme-us.core-engineer bash "$here/zse-statusline.sh" |
  sed $'s/\e\\[[0-9;]*m//g')" "   acme-us · core-engineer  444455556666 · us-east-1"

# Without [default]: the source profile's region is the home region.
check "home from source profile" "$(run AWS_CONFIG_FILE="$tmp/config2" ZSE_AWS_PROFILES=beta.reader)" \
  "   beta · reader  777700001111"
check "other than source region" "$(run AWS_CONFIG_FILE="$tmp/config2" ZSE_AWS_PROFILES=gamma.reader)" \
  "   gamma · reader  eu-central-1"
check "AWS_REGION wins" "$(run AWS_CONFIG_FILE="$tmp/config2" AWS_REGION=eu-central-1 ZSE_AWS_PROFILES=gamma.reader)" \
  "   gamma · reader "

# In a zse session the registry wins over ZSE_AWS_PROFILES (zse aws NAME …).
mkdir -p "$tmp/state/zse/sessions"
printf 'use_case=code\naws_profile=acme-us.core-engineer,plain\n' >"$tmp/state/zse/sessions/s1"
printf 'use_case=code\naws_profile=\n' >"$tmp/state/zse/sessions/s2"
printf 'use_case=code\n' >"$tmp/state/zse/sessions/s3"
st=XDG_STATE_HOME=$tmp/state
p=ZSE_AWS_PROFILES=acme-dev.core-admin-read
check "registry wins" "$(run $st $p ZELLIJ_SESSION_NAME=s1)" \
  "   acme-us · core-engineer  444455556666 · us-east-1 +1"
check "registry set to none" "$(run $st $p ZELLIJ_SESSION_NAME=s2)" ""
check "no aws_profile line" "$(run $st $p ZELLIJ_SESSION_NAME=s3)" \
  "   acme-dev · core-admin-read  123412341234"
check "no registry file" "$(run $st $p ZELLIJ_SESSION_NAME=nope)" \
  "   acme-dev · core-admin-read  123412341234"

# Groups, careful mark and role underline (work-file rules, env first).
raw() {
  echo '{}' | env -i HOME="$tmp" PATH="$PATH" AWS_CONFIG_FILE="$tmp/config" \
    ZSE_CACHE="$tmp/cache" "$@" bash "$here/zse-statusline.sh"
}
bgof() { raw "$@" | grep -oE '48;2;[0-9]+;[0-9]+;[0-9]+m' | sed -n 2p; }
check "logo AWS orange" "$(raw ZSE_AWS_PROFILES=acme-dev.core-admin-read | grep -cF $'48;2;255;153;0m')" 1
check "dev green" "$(bgof ZSE_AWS_PROFILES=acme-dev.core-admin-read)" '48;2;127;169;138m'
check "testing yellow" "$(bgof ZSE_AWS_PROFILES=acme-testing-3.core-engineer)" '48;2;233;220;140m'
check "preprod gold" "$(bgof ZSE_AWS_PROFILES=acme-preprod.core-engineer)" '48;2;212;160;23m'
check "prod red" "$(bgof ZSE_AWS_PROFILES=acme-prod-007.core-admin-read)" '48;2;200;50;50m'
check "unknown grey" "$(bgof ZSE_AWS_PROFILES=acme-us.core-engineer)" '48;2;107;112;120m'
G='ZSE_AWS_GROUPS=^(root|iam)$=platform; ^lab-=dev ;^stats$=prod'
check "rule platform" "$(bgof "$G" ZSE_AWS_PROFILES=iam.core-admin-read)" '48;2;138;79;208m'
check "rule dev" "$(bgof "$G" ZSE_AWS_PROFILES=lab-12.core-engineer)" '48;2;127;169;138m'
check "platform label" "$(run "$G" ZSE_AWS_PROFILES=iam.core-admin-read)" " $(printf '\xee\x9e\xad')  $(printf '\xf3\xb0\xa6\x9d') PLATFORM · iam · core-admin-read "
check "careful except" "$(run "$G" ZSE_AWS_CAREFUL_EXCEPT='^stats$' ZSE_AWS_PROFILES=stats.core-admin-read)" " $(printf '\xee\x9e\xad')  PROD · stats · core-admin-read "
check "careful extra" "$(run ZSE_AWS_CAREFUL='^acme-dev$' ZSE_AWS_PROFILES=acme-dev.core-admin-read | grep -cF "$(printf '\xf3\xb0\xa6\x9d')")" 1
check "no careful on dev" "$(run ZSE_AWS_PROFILES=acme-dev.core-admin-read | grep -cF "$(printf '\xf3\xb0\xa6\x9d')")" 0
check "read no underline" "$(raw ZSE_AWS_PROFILES=acme-dev.core-admin-read | grep -cE $'\e\\[4(:2)?m')" 0
check "write underline" "$(raw ZSE_AWS_PROFILES=acme-dev.core-engineer | grep -cF $'\e[4m')" 1
check "admin double" "$(raw ZSE_AWS_PROFILES=acme-dev.admin | grep -cF $'\e[4:2m')" 1
check "riskiest: prod over dev" "$(run 'ZSE_AWS_PROFILES=acme-dev.admin acme-prod.core-admin-read' | grep -c 'acme-prod')" 1
mkdir -p "$tmp/xdg/zse"
printf '%s\n' "# work" "ZSE_AWS_GROUPS='^iam$=platform'" >"$tmp/xdg/zse/work.zsh"
check "groups from work file" "$(bgof XDG_CONFIG_HOME="$tmp/xdg" ZSE_AWS_PROFILES=iam.reader)" '48;2;138;79;208m'
check "env empty beats work file" "$(bgof XDG_CONFIG_HOME="$tmp/xdg" ZSE_AWS_GROUPS= ZSE_AWS_PROFILES=iam.reader)" '48;2;107;112;120m'
check "NO_COLOR plain" "$(raw NO_COLOR=1 ZSE_AWS_PROFILES=acme-us.core-engineer | grep -c $'\e')" 0

if ((fails)); then
  echo "$fails failed"
  exit 1
fi
echo "all passed"
