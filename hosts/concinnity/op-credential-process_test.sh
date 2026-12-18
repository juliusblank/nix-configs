#!/usr/bin/env bash
# Tests for op-credential-process.sh with stub op, ykman and aws (no real
# 1Password, YubiKey or AWS). Needs bash, jq and GNU date on PATH.
# Run: bash hosts/concinnity/op-credential-process_test.sh
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
script="$here/op-credential-process.sh"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
fails=0

future=$(date -u -d '+6 hours' +%Y-%m-%dT%H:%M:%S+00:00)
past=$(date -u -d '-1 hour' +%Y-%m-%dT%H:%M:%S+00:00)

# The stub op keeps its items in $D/items/<id>.json and logs each call.
cat >"$root/op" <<'EOF'
#!/usr/bin/env bash
D=$STUB_DIR; echo "op $*" >>"$D/log"
case "$1 $2" in
  "item list")
    [[ -e $D/listfail ]] && exit 1
    jq -s '[.[] | {id, title, updated_at}]' "$D"/items/*.json 2>/dev/null || echo '[]' ;;
  "item get")
    if [[ $3 == base ]]; then
      echo '{"fields":[{"label":"access_key_id","value":"AKIA"},{"label":"secret_access_key","value":"SK"}]}'
    elif [[ $3 == session-base ]]; then
      n=$(find "$D/items" -name '*.json' | wc -l)
      ((n == 1)) || { echo "[ERROR] More than one item matches" >&2; exit 1; }
      cat "$D"/items/*.json
    else cat "$D/items/$3.json"; fi ;;
  "item edit")
    id=$3; exp=$(printf '%s\n' "$@" | sed -n 's/^Expiration\[text\]=//p')
    jq --arg e "$exp" '.updated_at="9999" | .fields=[.fields[] | if .label=="Expiration" then .value=$e else . end]' \
      "$D/items/$id.json" >"$D/tmp" && mv "$D/tmp" "$D/items/$id.json" ;;
  "item create")
    exp=$(printf '%s\n' "$@" | sed -n 's/^Expiration\[text\]=//p')
    jq -n --arg e "$exp" '{id:"new",title:"session-base",updated_at:"9999",fields:[{label:"Expiration",value:$e},{label:"AccessKeyId",value:"ASIA"},{label:"SecretAccessKey",value:"S"},{label:"SessionToken",value:"T"}]}' >"$D/items/new.json" ;;
  "item delete") rm -f "$D/items/$3.json" ;;
  "read "*) echo "val-${2##*/}" ;;
  *) exit 2 ;;
esac
EOF
cat >"$root/ykman" <<'EOF'
#!/usr/bin/env bash
echo "ykman $*" >>"$STUB_DIR/log"; echo 123456
EOF
cat >"$root/aws" <<'EOF'
#!/usr/bin/env bash
echo "aws $*" >>"$STUB_DIR/log"; sleep "${STUB_STS_SLEEP:-0}"
[[ -e $STUB_DIR/stsfail ]] && { echo "AccessDenied" >&2; exit 254; }
jq -n --arg e "$STUB_FUTURE" '{Credentials:{AccessKeyId:"ASIA",SecretAccessKey:"S",SessionToken:"T",Expiration:$e}}'
EOF
chmod +x "$root/op" "$root/ykman" "$root/aws"

# setup NAME: a fresh stub state. item ID UPDATED EXPIRATION adds a cache item.
setup() {
  export STUB_DIR="$root/$1" STUB_FUTURE="$future"
  mkdir -p "$STUB_DIR/items" "$STUB_DIR/lock"
  : >"$STUB_DIR/log"
}
item() {
  jq -n --arg id "$1" --arg u "$2" --arg e "$3" \
    '{id:$id,title:"session-base",updated_at:$u,fields:[{label:"Expiration",value:$e},{label:"AccessKeyId",value:("ak-"+$id)},{label:"SecretAccessKey",value:"S"},{label:"SessionToken",value:"T"}]}' \
    >"$STUB_DIR/items/$1.json"
}
run() {
  OPCP_OP="$root/op" OPCP_YKMAN="$root/ykman" OPCP_AWS="$root/aws" OPCP_LOCK_DIR="$STUB_DIR/lock" \
    bash "$script" op://v/base "${1-arn:aws:iam::1:mfa/u}"
}
check() { # check NAME CONDITION...
  local name=$1; shift
  if "$@"; then echo "ok   $name"; else echo "FAIL $name"; fails=$((fails + 1)); fi
}
calls() { grep -c "^$1" "$STUB_DIR/log"; }

setup valid
item c1 2026-12-01 "$future"
out=$(run)
check "valid cache: returns it" [ "$(jq -r .AccessKeyId <<<"$out")" = ak-c1 ]
check "valid cache: no GetSessionToken" [ "$(calls aws)" = 0 ]
check "valid unique cache: no item list" [ "$(calls 'op item list')" = 0 ]

setup expired
item c1 2026-12-01 "$past"
out=$(run)
check "expired cache: one GetSessionToken" [ "$(calls 'aws sts get-session-token')" = 1 ]
check "expired cache: edits by ID" grep -q '^op item edit c1 ' "$STUB_DIR/log"
check "expired cache: no create" [ "$(calls 'op item create')" = 0 ]
check "expired cache: returns session" [ "$(jq -r .SessionToken <<<"$out")" = T ]

setup dups-valid
item old1 2026-12-01 "$past"
item new1 2026-12-10 "$future"
item old2 2026-12-05 "$past"
out=$(run)
check "duplicates: uses the newest" [ "$(jq -r .AccessKeyId <<<"$out")" = ak-new1 ]
check "duplicates: no GetSessionToken, no create" [ "$(calls aws)$(calls 'op item create')" = 00 ]

setup dups-expired
item old1 2026-12-01 "$past"
item new1 2026-12-10 "$past"
item old2 2026-12-05 "$past"
run >/dev/null
check "duplicates expired: edits the newest" grep -q '^op item edit new1 ' "$STUB_DIR/log"
check "duplicates expired: archives the others" [ "$(ls "$STUB_DIR/items")" = new1.json ]
check "duplicates expired: no create" [ "$(calls 'op item create')" = 0 ]

setup none
run >/dev/null
check "no cache: creates one" [ "$(calls 'op item create')" = 1 ]

setup listfail
item c1 2026-12-01 "$past"
touch "$STUB_DIR/listfail"
run >/dev/null 2>&1
check "op list fails: exit non-zero" [ $? -ne 0 ]
check "op list fails: no GetSessionToken, no create" [ "$(calls aws)$(calls 'op item create')" = 00 ]

setup stsfail
item c1 2026-12-01 "$past"
touch "$STUB_DIR/stsfail"
run >/dev/null 2>&1
check "GetSessionToken fails: exit non-zero" [ $? -ne 0 ]
check "GetSessionToken fails: lock released" [ -z "$(ls "$STUB_DIR/lock")" ]

setup parallel
item c1 2026-12-01 "$past"
export STUB_STS_SLEEP=1
for _ in 1 2 3 4 5; do run >"$STUB_DIR/out.$RANDOM" & done
wait
unset STUB_STS_SLEEP
check "5 parallel callers, expired cache: one GetSessionToken" [ "$(calls 'aws sts get-session-token')" = 1 ]
check "5 parallel callers: all return the session" [ "$(cat "$STUB_DIR"/out.* | jq -r .SessionToken | sort -u)" = T ]

setup nomfa
out=$(run "")
check "no MFA serial: raw keys" [ "$(jq -r .AccessKeyId <<<"$out")" = val-access_key_id ]

if ((fails)); then echo "$fails checks failed"; exit 1; fi
echo "all checks passed"
