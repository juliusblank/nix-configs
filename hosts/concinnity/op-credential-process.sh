# op-credential-process ITEM [MFA_SERIAL] — credential_process for AWS profiles.
# ITEM is op://<vault>/<item> with fields access_key_id and secret_access_key.
# Without MFA_SERIAL it returns those keys. With it, it returns an MFA session
# (GetSessionToken, TOTP from the YubiKey) and caches the session in 1Password
# as the item "session-<item>" in the same vault.
#
# The cache is found by its title, but read and written by its ID: a title that
# matches several items makes `op item get TITLE` fail, which once read as "no
# cache" and created one more copy each time. A refresh holds a lock, so
# parallel callers (the AWS MCP proxy signs each request with new credentials)
# never use the same TOTP code twice; AWS refuses a reused code (AccessDenied).
#
# Tests replace the tools with OPCP_OP, OPCP_YKMAN, OPCP_AWS and OPCP_LOCK_DIR.
set -euo pipefail
OP=${OPCP_OP:-op}
YKMAN=${OPCP_YKMAN:-ykman}
AWS=${OPCP_AWS:-aws}

item="$1"
mfa_serial="${2:-}"

# Without MFA serial, return raw IAM keys from 1Password.
if [[ -z $mfa_serial ]]; then
  ak=$($OP read "${item}/access_key_id")
  sk=$($OP read "${item}/secret_access_key")
  jq -n --arg ak "$ak" --arg sk "$sk" '{Version:1,AccessKeyId:$ak,SecretAccessKey:$sk}'
  exit 0
fi

path=${item#op://}
vault=${path%%/*}
item_name=${path#*/}
cache_item="session-${item_name}"

field() { jq -r --arg l "$2" '.fields[] | select(.label==$l) | .value // empty' <<<"$1"; }

# The IDs of all cache items, newest first. Fails (no output) when op fails:
# never read that as "no cache".
cache_ids() {
  local list
  list=$($OP item list --vault "$vault" --format json) || return 1
  jq -r --arg t "$cache_item" '[.[] | select(.title==$t)] | sort_by(.updated_at) | reverse | .[].id' <<<"$list"
}

# Print the cached session as credential_process JSON when it is valid for 5
# more minutes; else fail. $1 is the cache item ID.
emit_cached() {
  local cached exp exp_epoch
  [[ -n $1 ]] || return 1
  cached=$($OP item get "$1" --vault "$vault" --format json) || return 1
  exp=$(field "$cached" Expiration)
  [[ -n $exp ]] || return 1
  exp_epoch=$(date -d "$exp" +%s 2>/dev/null) || return 1
  (($(date +%s) < exp_epoch - 300)) || return 1
  jq -n --arg ak "$(field "$cached" AccessKeyId)" --arg sk "$(field "$cached" SecretAccessKey)" \
    --arg st "$(field "$cached" SessionToken)" --arg ex "$exp" \
    '{Version:1,AccessKeyId:$ak,SecretAccessKey:$sk,SessionToken:$st,Expiration:$ex}'
}

# Fast path: one op call when the title is unique and the session is valid.
if cached=$($OP item get "$cache_item" --vault "$vault" --format json 2>/dev/null); then
  emit_cached "$(jq -r .id <<<"$cached")" && exit 0
else
  ids=$(cache_ids) || { echo "op-credential-process: cannot list items in vault $vault" >&2; exit 1; }
  emit_cached "$(head -n 1 <<<"$ids")" && exit 0
fi

# Refresh under a lock (mkdir is atomic). A lock older than 2 min is stale.
lock="${OPCP_LOCK_DIR:-${TMPDIR:-/tmp}}/op-credential-process.$(cksum <<<"$item" | cut -d' ' -f1).lock"
for ((i = 0; ; i++)); do
  mkdir "$lock" 2>/dev/null && break
  if [[ -n $(find "$lock" -maxdepth 0 -mmin +2 2>/dev/null) ]]; then
    rmdir "$lock" 2>/dev/null || true
    continue
  fi
  ((i < 120)) || { echo "op-credential-process: lock $lock held for 60 s" >&2; exit 1; }
  sleep 0.5
done
trap 'rmdir "$lock" 2>/dev/null || true' EXIT

# Another caller may have refreshed the cache while this one waited.
ids=$(cache_ids) || { echo "op-credential-process: cannot list items in vault $vault" >&2; exit 1; }
id=$(head -n 1 <<<"$ids")
emit_cached "$id" && exit 0

raw=$($OP item get "$item_name" --vault "$vault" --format json)
ak=$(field "$raw" access_key_id)
sk=$(field "$raw" secret_access_key)
totp=$($YKMAN oath accounts code --single "$mfa_serial")
unset AWS_SESSION_TOKEN AWS_PROFILE AWS_DEFAULT_PROFILE AWS_CREDENTIAL_EXPIRATION
session=$(AWS_ACCESS_KEY_ID="$ak" AWS_SECRET_ACCESS_KEY="$sk" \
  $AWS sts get-session-token --serial-number "$mfa_serial" --token-code "$totp" --output json)
s_ak=$(jq -r '.Credentials.AccessKeyId' <<<"$session")
s_sk=$(jq -r '.Credentials.SecretAccessKey' <<<"$session")
s_st=$(jq -r '.Credentials.SessionToken' <<<"$session")
s_ex=$(jq -r '.Credentials.Expiration' <<<"$session")

fields=("AccessKeyId[text]=$s_ak" "SecretAccessKey[password]=$s_sk"
  "SessionToken[password]=$s_st" "Expiration[text]=$s_ex")
if [[ -n $id ]]; then
  $OP item edit "$id" --vault "$vault" "${fields[@]}" >/dev/null
  # Archive older copies (from the bug above), so the title is unique again.
  tail -n +2 <<<"$ids" | while read -r old; do
    [[ -z $old ]] || $OP item delete "$old" --vault "$vault" --archive >/dev/null || true
  done
else
  $OP item create --vault "$vault" --category "API Credential" --title "$cache_item" "${fields[@]}" >/dev/null
fi

jq -n --arg ak "$s_ak" --arg sk "$s_sk" --arg st "$s_st" --arg ex "$s_ex" \
  '{Version:1,AccessKeyId:$ak,SecretAccessKey:$sk,SessionToken:$st,Expiration:$ex}'
