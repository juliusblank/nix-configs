# zse-friction.jq — events from chunks of Claude transcripts (roadmap #83).
#
# Input (jq -nR), per transcript:
#   "#F\t<file>\t<first>"   file: path relative to ~/.claude/projects;
#                            first: 1 when the chunk starts at byte 0
#   "<line number>\t<JSON>"  the lines of the chunk (number from the start
#                            of the file)
#   "#E\t<file>\t<bytes>\t<lines>"   end of the chunk (passed through)
#   "#T"                     the scan stopped early (passed through)
# Output: "<YYYY-MM>\t<event JSON>" per event; "#S\t<file>" when the first
# prompt of the file is /friction (the triage session must not feed itself;
# no events from it after that); the "#E" lines unchanged.

# Placeholders for the parts of an error that change from run to run.
def norm:
  gsub("https?://(?<h>[^/\\s\"'`<>)]+)[^\\s\"'`<>)]*"; "<url:\(.h)>")
  | gsub("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"; "<uuid>")
  | gsub("\\b(?=[0-9a-f]*[0-9])(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\\b"; "<sha>")
  | gsub("(~|\\.{1,2})?/[^\\s:\"'`)<>,]+"; "<path>")
  | gsub("[0-9]+"; "<n>")
  | gsub("\\s+"; " ")
  | ltrimstr(" ") | rtrimstr(" ");

# djb2 over the code points, as 8 hex digits.
def hash:
  reduce explode[] as $c (5381; (. * 33 + $c) % 4294967296)
  | [range(7; -1; -1) as $i | ((. / pow(16; $i)) | floor) % 16]
  | map("0123456789abcdef"[.:. + 1]) | join("");

def cred:
  test("AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{20,}|xox[abprs]-[A-Za-z0-9-]{10,}|sk-[A-Za-z0-9_-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY|ops_ey[A-Za-z0-9_-]{20,}|eyJ[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}\\.");

# The command without a leading `cd DIR &&`; its first words without the
# repo and directory flags (`gh -R x pr create` → `gh pr create`).
def strip_cd: sub("^\\s*cd\\s+[^;&|]*(&&|;)\\s*"; "");
def words($n): strip_cd | gsub("(^|\\s)-(R|C)\\s+\\S+"; "") | [splits("\\s+") | select(. != "")][:$n] | join(" ");
def head2: words(2);

def write_cmd:
  strip_cd | gsub("(^|\\s)-(R|C)\\s+\\S+"; "") | test("(^|[;&|(]\\s*)(gh (pr (create|edit|merge|comment|ready|close)|issue (create|comment|edit)|release create|api [^|;]*-X ?(POST|PATCH|PUT|DELETE))|git (push|commit|tag|rebase|reset|merge|worktree add)|just deploy)\\b");

def text_of:
  if type == "string" then .
  elif type == "array" then [.[] | select(type == "object" and .type == "text") | .text] | join("\n")
  else "" end;

# The error text without the "Exit code N" line and the tool_use_error tags.
def clean:
  sub("^Exit code [0-9]+\\n?"; "")
  | gsub("</?tool_use_error>"; "")
  | ltrimstr("\n");

def kind_of($err; $tool; $cmd):
  if ($err | test("Operation not permitted|[Ss]andbox|denied"; "")) then "sandbox"
  elif ($err | test("did not complete within|moved to the background|timed out|[Tt]imeout"; "")) then "timeout"
  elif ($tool == "Bash" and ($cmd | write_cmd) and ($err | clean | test("^\\s*$"))) then "silent"
  else "tool_error" end;

def event($kind; $tool; $cmd; $err; $ref; $at; $sid; $sigtail):
  {at: $at, project: .project, session: $sid, kind: $kind,
   sig: ([$kind, $tool, ($cmd | head2), $sigtail] | join("|") | hash),
   tool: $tool, cmd: ($cmd | strip_cd | .[:80]), err: ($err | .[:300]), ref: $ref};

def prompt_text:
  if (.message.content | type) == "string" then [.message.content]
  else [.message.content[]? | select(.type == "text") | .text] end;

def is_human($t):
  ($t | test("^\\s*<") | not) or ($t | test("\\[Request interrupted by user"));

def fresh($file; $first):
  {file: $file, project: ($file | split("/")[0]), ids: {}, recent: [],
   last: {tool: "", cmd: ""}, seen_prompt: ($first != "1"), skipping: false, out: []};

foreach inputs as $raw (fresh(""; "0");
  .out = []
  | if ($raw | startswith("#F\t")) then ($raw | split("\t")) as $p | fresh($p[1]; $p[2])
    elif ($raw | test("^#[ET](\t|$)")) then .out = [$raw]
    elif .skipping then .
    else
  ($raw | capture("^(?<n>[0-9]+)\t(?<j>.*)$")? // null) as $c
  | (if $c == null then null else ($c.j | fromjson? // null) end) as $d
  | if $d == null then . else
  (.file + ":" + $c.n) as $ref
  | ($d.timestamp // "") as $at
  | ($d.sessionId // "") as $sid
  | if $d.type == "assistant" then
      reduce ($d.message.content[]? // empty) as $c (.;
        if $c.type == "tool_use" then
          ($c.name // "") as $tool
          | ($c.input | if type == "object" then (.command // .file_path // .pattern // .url // .skill // .query // tostring) else tostring end | tostring | .[:400]) as $cmd
          | ($tool + " " + ($cmd | words(3) | norm)) as $nc
          | .ids[$c.id] = {tool: $tool, cmd: $cmd}
          | .last = {tool: $tool, cmd: $cmd}
          # A retry: the same call again within 5 calls after a failure, or
          # after a write command that printed nothing (then: silent).
          | (.recent | map(.nc == $nc and .f != null) | index(true)) as $i
          | if $i != null then
              .recent[$i] as $r
              | .out += [event(if $r.f == "empty" then "silent" else "retry" end; $tool; $cmd; $r.err; $ref; $at; $sid; $r.err | norm | .[:160])]
              | .recent[$i].f = null
            else . end
          | .recent = (.recent + [{id: $c.id, tool: $tool, nc: $nc, f: null, err: ""}])[-5:]
        elif $c.type == "text" and (($c.text // "") | test("\\b(failed|did not work|didn't work|again with|I skipped)\\b"; "i")) then
          (($c.text | capture("(?<s>[^.\\n]*\\b(failed|did not work|didn't work|again with|I skipped)\\b[^.\\n]*)"; "i").s) // "") as $s
          | .out += [event("self_report"; .last.tool; .last.cmd; $s; $ref; $at; $sid; "")]
        else . end)
    elif $d.type == "user" and ($d.isMeta // false | not) then
      ($d | prompt_text) as $texts
      | (if (.seen_prompt | not) and ($texts | length) > 0 and ($texts[0] | test("^\\s*(<command-name>)?/friction\\b")) then .skipping = true | .out += ["#S\t" + .file] else . end)
      | (if ($texts | length) > 0 and ($d.message.content | type) == "string" then .seen_prompt = true else . end)
      | reduce ($texts[] | select(is_human(.))) as $t (.;
          if ($t | test("\\[Request interrupted by user")) or
             (($t | length) < 400 and ($t | .[:120] | test("\\b(no|don't|dont|stop|wrong|again)\\b"; "i"))) then
            .out += [event("correction"; .last.tool; .last.cmd; ($t | .[:300]); $ref; $at; $sid; "")]
          else . end)
      | reduce ($d.message.content[]? | select(type == "object" and .type == "tool_result")) as $r (.;
          (.ids[$r.tool_use_id] // {tool: "?", cmd: ""}) as $u
          | ($r.content | text_of) as $txt
          | if $r.is_error == true then
              ($txt | clean) as $err
              | kind_of($txt; $u.tool; $u.cmd) as $k
              | .out += [event($k; $u.tool; $u.cmd; $err; $ref; $at; $sid; ($err | norm | .[:160]))]
              | .recent |= map(if .id == $r.tool_use_id then .f = "fail" | .err = $err else . end)
            elif $u.tool == "Bash" and ($u.cmd | write_cmd) and ($txt | test("^\\s*(\\(Bash completed with no output\\))?\\s*$")) then
              .recent |= map(if .id == $r.tool_use_id then .f = "empty" | .err = "" else . end)
            else . end)
    else . end
  end end;
  .out[]
  | if type == "string" then .
    elif ((.cmd + " " + .err) | cred) then empty
    else "\(.at[:7])\t\(tojson)" end
)
