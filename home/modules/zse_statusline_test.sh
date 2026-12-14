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
  "☁ acme-dev · core-admin-read · 111122223333"
check "other region shown" "$(run ZSE_AWS_PROFILES=acme-us.core-engineer)" \
  "☁ acme-us · core-engineer · 444455556666 · us-east-1"
check "no dot, no role_arn" "$(run ZSE_AWS_PROFILES=plain)" "☁ plain"
check "unknown profile" "$(run ZSE_AWS_PROFILES=nope.role)" "☁ nope · role"
check "more profiles" "$(run 'ZSE_AWS_PROFILES=acme-dev.core-admin-read acme-us.core-engineer')" \
  "☁ acme-dev · core-admin-read · 111122223333 +1"
check "cache written" "$(sed -n 's/^account=//p' "$tmp/cache/aws-profile/acme-dev.core-admin-read")" \
  "111122223333"

# A newer config file replaces the cached values.
sleep 1
sed -i.bak 's/111122223333/123412341234/' "$tmp/config"
check "cache refreshed" "$(run ZSE_AWS_PROFILES=acme-dev.core-admin-read)" \
  "☁ acme-dev · core-admin-read · 123412341234"

# A cache that cannot be written still gives the values.
check "no cache dir" "$(echo '{}' | env -i HOME="$tmp" PATH="$PATH" AWS_CONFIG_FILE="$tmp/config" \
  ZSE_CACHE=/nonexistent/zse ZSE_AWS_PROFILES=acme-us.core-engineer bash "$here/zse-statusline.sh" |
  sed $'s/\e\\[[0-9;]*m//g')" "☁ acme-us · core-engineer · 444455556666 · us-east-1"

# Without [default]: the source profile's region is the home region.
check "home from source profile" "$(run AWS_CONFIG_FILE="$tmp/config2" ZSE_AWS_PROFILES=beta.reader)" \
  "☁ beta · reader · 777700001111"
check "other than source region" "$(run AWS_CONFIG_FILE="$tmp/config2" ZSE_AWS_PROFILES=gamma.reader)" \
  "☁ gamma · reader · eu-central-1"
check "AWS_REGION wins" "$(run AWS_CONFIG_FILE="$tmp/config2" AWS_REGION=eu-central-1 ZSE_AWS_PROFILES=gamma.reader)" \
  "☁ gamma · reader"

# Time left from the zse side-car.
mkdir -p "$tmp/cache/sessions"
echo 'AWS_SESSION_EXPIRATION=2026-01-01T12:00:00Z' >"$tmp/cache/sessions/s1.env"
noon=$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' 2026-01-01T12:00:00Z +%s 2>/dev/null ||
  date -u -d 2026-01-01T12:00:00Z +%s)
p=ZSE_AWS_PROFILES=plain
check "hours left" "$(run $p ZELLIJ_SESSION_NAME=s1 ZSE_NOW=$((noon - 7300)))" "☁ plain · 2h left"
check "minutes left" "$(run $p ZELLIJ_SESSION_NAME=s1 ZSE_NOW=$((noon - 1800)))" "☁ plain · 30m left"
check "short left" "$(run $p ZELLIJ_SESSION_NAME=s1 ZSE_NOW=$((noon - 300)))" "☁ plain · 5m left"
check "expired" "$(run $p ZELLIJ_SESSION_NAME=s1 ZSE_NOW=$((noon + 1)))" "☁ plain · expired"
check "short is orange" "$(echo '{}' | env -i HOME="$tmp" PATH="$PATH" AWS_CONFIG_FILE="$tmp/config" \
  ZSE_CACHE="$tmp/cache" $p ZELLIJ_SESSION_NAME=s1 ZSE_NOW=$((noon - 300)) \
  bash "$here/zse-statusline.sh" | command grep -c $'\e\\[38;5;214m')" "1"
echo 'AWS_SESSION_EXPIRATION=' >"$tmp/cache/sessions/s2.env"
check "no expiry" "$(run $p ZELLIJ_SESSION_NAME=s2)" "☁ plain"

if ((fails)); then
  echo "$fails failed"
  exit 1
fi
echo "all passed"
