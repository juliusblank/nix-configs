# zse-friction — friction collector and triage store (roadmap #83).
#
# Plain bash + jq, no LLM, no network. Run by the `zse-friction` wrapper in
# zellij.nix, which sets JQ, FIND (GNU find), AWK (gawk), ZSE_FRICTION_JQ (the
# extractor, zse-friction.jq).
#
#   zse-friction tick                  the zse agent (#78) calls it every
#                                      tick; scans when the last full scan
#                                      is ZSE_FRICTION_SCAN_H h (24) old
#   zse-friction scan                  read the new lines of every
#                                      transcript, update the groups
#   zse-friction report [--json] [--days N] [--all]
#                                      the groups: new and regressed first,
#                                      then by sessions × count
#   zse-friction show SIG [N]          up to N (3) samples of a group, with
#                                      the lines before each
#   zse-friction set SIG STATE [--pr URL] [--note TEXT]
#                                      STATE: new watch fixed wontfix
#   zse-friction triaged               write last-triage (the /friction
#                                      skill calls it at the end)
#
# Files in ZSE_FRICTION_DIR (~/.local/state/zse/friction, mode 600):
#   offsets.json         per transcript: bytes and lines read, skip flag
#   events-YYYY-MM.jsonl one event per line (month of the event); months
#                        older than ZSE_FRICTION_KEEP_D days (90) are removed
#   groups.json          per signature: counts, samples, state
#   last-scan last-triage
#
# A scan stops after ZSE_FRICTION_MAX s (30) and saves the offsets; the next
# tick continues (last-scan is written only by a full scan). A transcript
# that has not changed in ZSE_FRICTION_KEEP_D days is not read on the first
# scan. Groups with fewer than ZSE_FRICTION_MIN (2) events are left out of
# the report and the counts unless --all.

set -u
umask 077

JQ=${JQ:-jq}
FIND=${FIND:-find}
AWK=${AWK:-gawk}
EXTRACT=${ZSE_FRICTION_JQ:-$(dirname "$0")/zse-friction.jq}
PROJECTS=${ZSE_FRICTION_PROJECTS:-$HOME/.claude/projects}
DIR=${ZSE_FRICTION_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/zse/friction}
SCAN_H=${ZSE_FRICTION_SCAN_H:-24}
MAX_S=${ZSE_FRICTION_MAX:-30}
KEEP_D=${ZSE_FRICTION_KEEP_D:-90}
MIN=${ZSE_FRICTION_MIN:-2}
NOW=${ZSE_FRICTION_NOW:-$(date +%s)}

die() { echo "zse-friction: $*" >&2; exit 1; }
iso() { date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }
month_of() { date -u -r "$1" +%Y-%m 2>/dev/null || date -u -d "@$1" +%Y-%m; }

{ mkdir -p "$DIR" && chmod 700 "$DIR"; } || die "cannot create $DIR"

# ----- scan -----

declare -A OFF LINES SKIP

load_offsets() {
  [[ -s $DIR/offsets.json ]] || return 0
  local k o l s
  while IFS=$'\t' read -r k o l s; do
    OFF[$k]=$o LINES[$k]=$l SKIP[$k]=$s
  done < <("$JQ" -r 'to_entries[] | [.key, .value.o, .value.l, (.value.s // 0)] | @tsv' "$DIR/offsets.json")
}

save_offsets() {
  local k
  for k in "${!OFF[@]}"; do
    printf '%s\t%s\t%s\t%s\n' "$k" "${OFF[$k]}" "${LINES[$k]:-0}" "${SKIP[$k]:-0}"
  done | "$JQ" -Rn '[inputs | split("\t") | {key: .[0], value: {o: (.[1] | tonumber), l: (.[2] | tonumber), s: (.[3] | tonumber)}}] | from_entries' \
    >"$DIR/offsets.json.tmp" && mv "$DIR/offsets.json.tmp" "$DIR/offsets.json"
}

# READ_AWK — one gawk over all transcripts to read. Per file: "#F", the
# new complete lines (numbered from the start of the file; big successful
# tool results carry no event and are left out) and "#E" with the bytes and
# lines read. A partial last line is read at the next scan. After MAX_S
# seconds it prints "#T" and stops at the next file.
READ_AWK='
  BEGIN {
    t0 = systime()
    while ((getline l < offs) > 0) { split(l, p, "\t"); O[p[1]] = p[2]; S[p[1]] = p[3] }
  }
  BEGINFILE {
    if (systime() - t0 >= max) { print "#T"; exit }
    rel = substr(FILENAME, length(root) + 2); off = O[rel] + 0; bytes = 0
    printf "#F\t%s\t%d\n", rel, off == 0
  }
  RT != "\n" { nextfile }
  { bytes += length($0) + 1 }
  bytes <= off || S[rel] == 1 { next }
  /"type":"(user|assistant)"/ && !(length($0) > 3000 && /"tool_result"/ && !/"is_error":true/) { print FNR "\t" $0 }
  ENDFILE { if (rel != "") printf "#E\t%s\t%d\t%d\n", rel, (bytes > off ? bytes : off), FNR - (RT != "\n" && FNR > 0) }'

cmd_scan() {
  local rel size mtime done=1 old=$((NOW - KEEP_D * 86400)) tag a b c
  local -a todo=()
  load_offsets
  [[ -d $PROJECTS ]] || { echo "zse-friction: no $PROJECTS" >&2; return 0; }
  TMP=$(mktemp -d) || die "no temp dir"
  trap 'rm -rf "$TMP"' EXIT
  : >"$TMP/offs"
  while IFS=$'\t' read -r size mtime rel; do
    mtime=${mtime%.*}
    # First sight of an old transcript: mark it read, do not parse it.
    if [[ -z ${OFF[$rel]:-} ]] && ((mtime < old)); then
      OFF[$rel]=$size LINES[$rel]=0
      continue
    fi
    [[ ${OFF[$rel]:-0} == "$size" ]] && continue
    # Shorter than before: read it again from the start.
    ((size < ${OFF[$rel]:-0})) && OFF[$rel]=0 LINES[$rel]=0 SKIP[$rel]=0
    printf '%s\t%s\t%s\n' "$rel" "${OFF[$rel]:-0}" "${SKIP[$rel]:-0}" >>"$TMP/offs"
    todo+=("$PROJECTS/$rel")
  done < <("$FIND" "$PROJECTS" -name '*.jsonl' -type f -printf '%s\t%T@\t%P\n' 2>/dev/null)
  if ((${#todo[@]})); then
    while IFS=$'\t' read -r tag a b c; do
      case $tag in
        '#E') OFF[$a]=$b LINES[$a]=$c ;;
        '#S') SKIP[$a]=1 ;;
        '#T') done=0 ;;
        ????-??) printf '%s\n' "$a" >>"$DIR/events-$tag.jsonl" ;;
      esac
    done < <("$AWK" -b -v offs="$TMP/offs" -v root="$PROJECTS" -v max="$MAX_S" "$READ_AWK" "${todo[@]}" |
      "$JQ" -nrR -f "$EXTRACT" 2>"$TMP/jq.err")
    [[ -s $TMP/jq.err ]] && echo "zse-friction: jq: $(head -c 300 "$TMP/jq.err")" >&2
  fi
  save_offsets
  prune
  build_groups
  chmod 600 "$DIR"/* 2>/dev/null
  if ((done)); then
    iso "$NOW" >"$DIR/last-scan"
  else
    echo "zse-friction: scan stopped after ${MAX_S}s; the next tick continues" >&2
  fi
  return 0
}

# prune — remove month files older than KEEP_D days.
prune() {
  local cut f m
  cut=$(month_of $((NOW - KEEP_D * 86400)))
  for f in "$DIR"/events-*.jsonl; do
    [[ -e $f ]] || continue
    m=${f##*/events-}
    m=${m%.jsonl}
    [[ $m < $cut ]] && rm -f "$f"
  done
  return 0
}

# build_groups — aggregate all events by signature and merge the states of
# groups.json. A fixed group with an event after its closed date is
# regressed. A group whose events have aged out keeps its state only when
# it is not new.
build_groups() {
  local old=$DIR/groups.json
  [[ -s $old ]] || old=/dev/null
  cat "$DIR"/events-*.jsonl 2>/dev/null | "$JQ" -n --slurpfile o "$old" '
    ($o[0] // {}) as $old
    | [inputs] | group_by(.sig)
    | map(sort_by(.at) | {key: .[0].sig, value: {
        kind: .[0].kind, tool: (last.tool), cmd: (last.cmd), err: (last.err),
        count: length, sessions: (map(.session) | unique | length),
        projects: (map(.project) | unique), first: .[0].at, last: (last.at),
        samples: (.[-3:] | map(.ref) | reverse)}})
    | from_entries as $new
    | ($old | with_entries(select(.value.state != null and .value.state != "new"
        and ($new[.key] | not)) | .value.count = 0)) as $kept
    | $kept + ($new | with_entries(
        ($old[.key] // {}) as $o
        | .value += {state: ($o.state // "new"), pr: ($o.pr // null),
                     note: ($o.note // null), closed: ($o.closed // null)}
        | if .value.state == "fixed" and .value.closed != null and .value.last > .value.closed
          then .value.state = "regressed" else . end))' >"$DIR/groups.json.tmp" &&
    mv "$DIR/groups.json.tmp" "$DIR/groups.json"
}

cmd_tick() {
  local at since
  if [[ -s $DIR/last-scan ]]; then
    at=$(<"$DIR/last-scan")
    since=$(date -u -j -f %Y-%m-%dT%H:%M:%SZ "$at" +%s 2>/dev/null || date -u -d "$at" +%s 2>/dev/null || echo 0)
    ((NOW - since >= SCAN_H * 3600)) || return 0
  fi
  cmd_scan
}

# ----- report, show, set -----

# The report filter: open groups (not fixed / wontfix), MIN events or more,
# last seen in the last DAYS days; sorted new and regressed first.
REPORT_JQ='
  to_entries | map(.value + {sig: .key})
  | map(select($all or ((.state | IN("fixed", "wontfix") | not) and .count >= $min)))
  | map(select($days == 0 or .last >= $since))
  | sort_by([(if .state == "regressed" then 0 elif .state == "new" then 1 else 2 end),
             -(.sessions * .count * (if .kind == "self_report" then 0.25 else 1 end))])'

cmd_report() {
  local json=0 days=0 all=false since
  while (($#)); do
    case $1 in
      --json) json=1 ;;
      --all) all=true ;;
      --days) days=${2:?--days N}; shift ;;
      *) die "report: unknown option $1" ;;
    esac
    shift
  done
  if [[ ! -s $DIR/groups.json ]]; then
    if ((json)); then echo '[]'; else echo "No groups yet (run: zse-friction scan)."; fi
    return 0
  fi
  since=$(iso $((NOW - days * 86400)))
  if ((json)); then
    "$JQ" --argjson all "$all" --argjson min "$MIN" --argjson days "$days" --arg since "$since" "$REPORT_JQ" "$DIR/groups.json"
  else
    "$JQ" -r --argjson all "$all" --argjson min "$MIN" --argjson days "$days" --arg since "$since" "$REPORT_JQ"'
      | def pad($n): tostring | gsub("\\s+"; " ") | .[:$n] | . + ([range($n - length)] | map(" ") | add // "");
        def row: [(.[0] | pad(8)), (.[1] | pad(9)), (.[2] | pad(4)), (.[3] | pad(4)), (.[4] | pad(4)),
                  (.[5] | pad(11)), (.[6] | pad(28)), (.[7] | pad(110))] | join(" ") | sub("\\s+$"; "");
        (["SIG", "STATE", "N", "SESS", "PROJ", "KIND", "TOOL", "COMMAND :: ERROR"] | row),
        (.[] | [.sig, .state, .count, .sessions, (.projects | length), .kind, .tool, (.cmd[:40] + " :: " + .err)] | row)' \
      "$DIR/groups.json"
  fi
}

# resolve SIG — a unique signature for a prefix.
resolve() {
  local -a m
  [[ -s $DIR/groups.json ]] || die "no groups"
  mapfile -t m < <("$JQ" -r --arg p "$1" 'keys[] | select(startswith($p))' "$DIR/groups.json")
  ((${#m[@]} == 1)) || die "${#m[@]} groups match '$1'"
  echo "${m[0]}"
}

cmd_show() {
  local sig n=${2:-3} ref file line
  sig=$(resolve "${1:?show SIG [N]}") || exit 1
  "$JQ" -r --arg s "$sig" '.[$s] | "\($s)  \(.state)  \(.kind)  \(.count) events, \(.sessions) sessions, \(.projects | join(" "))\n\(.first) … \(.last)"' "$DIR/groups.json"
  while read -r ref; do
    file=$PROJECTS/${ref%:*} line=${ref##*:}
    echo
    echo "--- $ref"
    [[ -r $file ]] || { echo "(transcript gone)"; continue; }
    sed -n "$((line > 8 ? line - 8 : 1)),${line}p" "$file" | "$JQ" -r '
      select(.type == "user" or .type == "assistant")
      | .type as $t | .message.content
      | if type == "string" then "\($t): \(.[:300])"
        else .[] | if .type == "tool_use" then "  call \(.name): \(.input | (.command // .file_path // tostring) | tostring | .[:300])"
          elif .type == "tool_result" then "  result\(if .is_error then " (error)" else "" end): \(.content | if type == "string" then . else [.[]? | .text? // empty] | join(" ") end | .[:300])"
          elif .type == "text" then "\($t): \(.text | .[:300])"
          else empty end end' 2>/dev/null
  done < <("$JQ" -r --arg s "$sig" '.[$s].samples[]' "$DIR/groups.json" | head -n "$n")
}

cmd_set() {
  local sig state pr="" note="" closed=null
  sig=$(resolve "${1:?set SIG STATE}") || exit 1
  state=${2:?set SIG STATE}
  shift 2
  case $state in new | watch | fixed | wontfix) ;; *) die "state: new watch fixed wontfix" ;; esac
  while (($#)); do
    case $1 in
      --pr) pr=${2:?--pr URL}; shift ;;
      --note) note=${2:?--note TEXT}; shift ;;
      *) die "set: unknown option $1" ;;
    esac
    shift
  done
  [[ $state == fixed || $state == wontfix ]] && closed="\"$(iso "$NOW")\""
  "$JQ" --arg s "$sig" --arg st "$state" --arg pr "$pr" --arg note "$note" --argjson c "$closed" '
    .[$s] |= (.state = $st | .closed = $c
      | if $pr != "" then .pr = $pr else . end
      | if $note != "" then .note = $note else . end)' "$DIR/groups.json" >"$DIR/groups.json.tmp" &&
    mv "$DIR/groups.json.tmp" "$DIR/groups.json"
  echo "$sig: $state"
}

case ${1:-} in
  tick) cmd_tick ;;
  scan) cmd_scan ;;
  report) shift; cmd_report "$@" ;;
  show) shift; cmd_show "$@" ;;
  set) shift; cmd_set "$@" ;;
  triaged) iso "$NOW" >"$DIR/last-triage" ;;
  *) echo "usage: zse-friction tick|scan|report [--json] [--days N] [--all]|show SIG [N]|set SIG STATE [--pr URL] [--note TEXT]|triaged" >&2; exit 2 ;;
esac
