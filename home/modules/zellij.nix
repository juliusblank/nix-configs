{
  config,
  pkgs,
  lib,
  ...
}:

let
  /**
    Short repo names for zse session names (`rev-<short>-<n>-…`). Work
    repos get theirs in the untracked work file (`ZSE_REPO_SHORT[repo]=…`,
    see zse-work.example.zsh). Repos without an entry get a rule in
    `_z_repo_short` (zse.zsh): drop `$ZSE_NAME_AFFIX-`, initials for 3+
    parts, else the first 8 chars.
  */
  zseRepoShort = {
    "nix-configs" = "nix";
  };

  /**
    What zse.zsh needs: the repo short names, the shade colours, Claude's
    colours and the tool paths, then zse.zsh itself. One file, so that the
    subshells of `zse pick` (fzf preview, reload, the review requests) get
    the same: they source `$ZSE_SOURCE`.
  */
  zseSource = pkgs.writeText "zse-source.zsh" ''
    typeset -gA ZSE_REPO_SHORT=(${
      lib.concatStringsSep " " (
        lib.mapAttrsToList (k: v: "${lib.escapeShellArg k} ${lib.escapeShellArg v}") zseRepoShort
      )
    })
    typeset -gA ZSE_SHADE_RGB=(${
      lib.concatMapStringsSep " " (
        sh: "${sh.type}-${toString sh.n} '${lib.concatMapStringsSep ";" toString sh.rgb}'"
      ) zseShadeList
    })
    typeset -gA ZSE_CLAUDE_COLOR=(${
      lib.concatStringsSep " " (lib.mapAttrsToList (k: v: "${k} ${v}") zseClaudeColor)
    })
    typeset -gx ZSE_TIMEOUT=${pkgs.coreutils}/bin/timeout
    typeset -gx ZSE_JQ=${pkgs.jq}/bin/jq
    source ${./zse.zsh}
  '';

  /**
    Loads zse: exports `ZSE_SOURCE` (see `zseSource`) and sources it. Used by
    ~/.zshrc and by `zse-pick`.
  */
  zsePrelude = ''
    typeset -gx ZSE_SOURCE=${zseSource}
    source ${zseSource}
  '';

  /**
    `zse-pick` — the zse session picker (`zse pick`) as a command, for the
    `Ctrl Space` binding: a floating pane that closes after the pick.
  */
  zsePick = pkgs.writeScriptBin "zse-pick" ''
    #!${pkgs.zsh}/bin/zsh -f
    ${zsePrelude}
    _zse_pick "$@"
  '';

  /**
    `zse-agent` — one run of the zse background agent (`zse agent tick`,
    roadmap #78): resource samples for `zse stats`, then the hook for
    automatic hibernation (`zse-hib tick`, #79), the friction collector
    (#83) and the PR conflict check (#86). The launchd agent below
    runs it every 5 min. `ZSE_ZSH` is the zsh that runs the tick under
    `timeout`.
  */
  zseAgent = pkgs.writeScriptBin "zse-agent" ''
    #!${pkgs.zsh}/bin/zsh -f
    # launchd starts the agent with no locale (C), and zsh then refuses the
    # icon escapes in zse.zsh (`character not in range`), so zse is not
    # defined and every tick exits 127.
    export LC_ALL=en_US.UTF-8
    export ZSE_ZSH=${pkgs.zsh}/bin/zsh
    ${zsePrelude}
    zse agent "''${@:-tick}"
  '';

  # ----- Colours (roadmap #42 phase 3) -----

  /**
    Four shades per type (base, lighter, darker, lightest) as RGB. The
    Zellij theme `zse-<type>-<n>` and the picker use them; `code-resume`
    uses `code`.
  */
  zseShades = {
    ticket = [
      [
        255
        194
        75
      ]
      [
        255
        215
        128
      ]
      [
        214
        158
        46
      ]
      [
        255
        235
        180
      ]
    ];
    project = [
      [
        255
        140
        50
      ]
      [
        255
        172
        105
      ]
      [
        214
        110
        30
      ]
      [
        255
        202
        155
      ]
    ];
    review = [
      [
        171
        224
        71
      ]
      [
        200
        240
        120
      ]
      [
        130
        185
        40
      ]
      [
        222
        250
        170
      ]
    ];
    review-doc = [
      [
        53
        187
        176
      ]
      [
        100
        215
        205
      ]
      [
        30
        150
        140
      ]
      [
        150
        235
        225
      ]
    ];
    explore = [
      [
        180
        130
        255
      ]
      [
        205
        170
        255
      ]
      [
        145
        95
        225
      ]
      [
        225
        200
        255
      ]
    ];
    code = [
      [
        81
        165
        250
      ]
      [
        130
        190
        255
      ]
      [
        50
        130
        215
      ]
      [
        175
        215
        255
      ]
    ];
    shift = [
      [
        255
        95
        95
      ]
      [
        255
        140
        140
      ]
      [
        210
        60
        60
      ]
      [
        255
        185
        185
      ]
    ];
    daily = [
      [
        170
        170
        170
      ]
      [
        200
        200
        200
      ]
      [
        140
        140
        140
      ]
      [
        225
        225
        225
      ]
    ];
  };

  /**
    Claude Code `/color` per use case (eight colours, no shades); daily
    keeps the default. `zse-claude` sends it on a new conversation.
  */
  zseClaudeColor = {
    ticket = "yellow";
    project = "orange";
    review = "green";
    review-doc = "cyan";
    explore = "purple";
    code = "blue";
    shift = "red";
    oncall = "red";
  };

  /**
    All `{ type, n, rgb }` shades, n from 1.
  */
  zseShadeList = lib.concatLists (
    lib.mapAttrsToList (
      type: shades:
      lib.imap1 (n: rgb: {
        inherit type n rgb;
      }) shades
    ) zseShades
  );

  /**
    The Zellij theme `name`, matched to the Ghostty "0x96f" theme, with the
    accent `a` (`[ r g b ]`) on the selected tab, table titles and the
    focused pane frame. Component format (Zellij 0.42+), not the legacy
    palette: the legacy mapping draws the selected row of lists and tables
    (session manager, plugin lists) as #434343 on #262427, which is hard to
    see. Selected rows are dark text on 0x96f blue instead.
  */
  mkZellijTheme =
    name: accent:
    let
      a = lib.concatMapStringsSep " " toString accent;
    in
    ''
      themes {
          ${name} {
              text_unselected {
                  base 255 255 255
                  background 38 36 39
                  emphasis_0 255 194 75
                  emphasis_1 53 187 176
                  emphasis_2 171 224 71
                  emphasis_3 255 117 181
              }
              text_selected {
                  base 255 255 255
                  background 67 67 67
                  emphasis_0 255 194 75
                  emphasis_1 53 187 176
                  emphasis_2 171 224 71
                  emphasis_3 255 117 181
              }
              ribbon_selected {
                  base 38 36 39
                  background ${a}
                  emphasis_0 255 39 64
                  emphasis_1 255 194 75
                  emphasis_2 255 117 181
                  emphasis_3 81 165 250
              }
              ribbon_unselected {
                  base 38 36 39
                  background 255 255 255
                  emphasis_0 255 39 64
                  emphasis_1 255 255 255
                  emphasis_2 81 165 250
                  emphasis_3 255 117 181
              }
              table_title {
                  base ${a}
                  background 38 36 39
                  emphasis_0 255 194 75
                  emphasis_1 53 187 176
                  emphasis_2 171 224 71
                  emphasis_3 255 117 181
              }
              table_cell_selected {
                  base 38 36 39
                  background 81 165 250
                  emphasis_0 38 36 39
                  emphasis_1 38 36 39
                  emphasis_2 38 36 39
                  emphasis_3 38 36 39
              }
              table_cell_unselected {
                  base 255 255 255
                  background 38 36 39
                  emphasis_0 255 194 75
                  emphasis_1 53 187 176
                  emphasis_2 171 224 71
                  emphasis_3 255 117 181
              }
              list_selected {
                  base 38 36 39
                  background 81 165 250
                  emphasis_0 38 36 39
                  emphasis_1 38 36 39
                  emphasis_2 38 36 39
                  emphasis_3 38 36 39
              }
              list_unselected {
                  base 255 255 255
                  background 38 36 39
                  emphasis_0 255 194 75
                  emphasis_1 53 187 176
                  emphasis_2 171 224 71
                  emphasis_3 255 117 181
              }
              frame_selected {
                  base ${a}
                  background 38 36 39
                  emphasis_0 255 194 75
                  emphasis_1 53 187 176
                  emphasis_2 255 117 181
                  emphasis_3 38 36 39
              }
              frame_highlight {
                  base 255 194 75
                  background 38 36 39
                  emphasis_0 255 117 181
                  emphasis_1 255 194 75
                  emphasis_2 255 194 75
                  emphasis_3 255 194 75
              }
              exit_code_success {
                  base 171 224 71
                  background 38 36 39
                  emphasis_0 53 187 176
                  emphasis_1 67 67 67
                  emphasis_2 255 117 181
                  emphasis_3 81 165 250
              }
              exit_code_error {
                  base 255 39 64
                  background 38 36 39
                  emphasis_0 255 194 75
                  emphasis_1 38 36 39
                  emphasis_2 38 36 39
                  emphasis_3 38 36 39
              }
              multiplayer_user_colors {
                  player_1 255 117 181
                  player_2 81 165 250
                  player_3 53 187 176
                  player_4 255 194 75
                  player_5 171 224 71
                  player_6 255 39 64
                  player_7 255 194 75
                  player_8 255 255 255
                  player_9 81 165 250
                  player_10 53 187 176
              }
          }
      }
    '';

  /**
    config.kdl with the theme `theme`; `extra` is appended (a theme block).
    Flat KDL — same base as what `programs.zellij.settings` used to emit,
    plus a `shared` keybind that opens the zse picker (`zse pick`: fzf
    with activity, icons and PR news) in a floating pane in one keystroke
    (`Ctrl Space`). `Ctrl Space` is unused by zsh at the prompt and by
    every other Zellij default binding. Zellij's own session manager stays
    on `Ctrl o` → `w`.
  */
  mkZellijConfig = theme: extra: ''
    // pbcopy on macOS only; elsewhere Zellij copies through OSC 52 into
    // the clipboard of the terminal the client runs in (roadmap #95).
    ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin "copy_command \"pbcopy\""}
    default_shell "zsh"
    pane_frames false
    scroll_buffer_size 50000
    theme "${theme}"
    // No resurrection: an EXITED session would come back with its old
    // saved layout. The zse registry (~/.local/state/zse/sessions)
    // records the sessions; `zse restore` re-creates them from the
    // current layout files.
    session_serialization false
    keybinds {
        shared {
            bind "Ctrl Space" {
                Run "${zsePick}/bin/zse-pick" {
                    floating true
                    close_on_exit true
                    name "zse pick"
                    // 80% of the screen, centred; Zellij's default is about half.
                    x "10%"
                    y "10%"
                    width "80%"
                    height "80%"
                }
                SwitchToMode "Normal"
            }
        }
    }
    ${extra}
  '';

  /**
    One config per shade, theme inline: `zse` starts a session with
    `zellij --config ~/.config/zellij/zse/<type>-<n>.kdl`, because Zellij
    0.45.1 ignores `options --theme` at creation.
  */
  zseShadeConfigs = lib.listToAttrs (
    map (
      sh:
      let
        theme = "zse-${sh.type}-${toString sh.n}";
      in
      lib.nameValuePair ".config/zellij/zse/${sh.type}-${toString sh.n}.kdl" {
        text = mkZellijConfig theme (mkZellijTheme theme sh.rgb);
      }
    ) zseShadeList
  );

  # ----- Session metadata -----

  /**
    `zse-meta KEY` — one name key of the current Zellij session from the zse
    registry (`~/.local/state/zse/sessions/<name>`, written by `zse`):
    `ticket`, `pr`, `owner`, `repo`, `slug`, `wt`, `title`, `hint`, `url`,
    `conv`, `prompt` (a code session's first prompt). Sessions from before the name schema have no keys; for them the
    key comes from the session name as before: `wt` is `pr-<n>` for
    `review-<repo>-pr<n>`, else the name; `pr` the `-pr<n>` number; `ticket`
    / `slug` / `url` the name. `conv` and `prompt` have no fallback (zse-claude derives `conv`).
  */
  /**
    The command a review session sends as its first prompt. A local wrapper
    under test (`review-plus@jbl-personal`: tktl-eng-delivery:review plus a
    diagram, an interview and a summary); decide whether it moves upstream
    into tktl-eng-delivery:review or goes away (SPEC roadmap #48). The review
    banner says that a local wrapper runs.
  */
  reviewCommand = "/review-plus:review";

  zseMeta = pkgs.writeShellScriptBin "zse-meta" ''
    set -uo pipefail
    key=''${1:?usage: zse-meta KEY}
    name=''${ZELLIJ_SESSION_NAME:?zse-meta: run inside a Zellij session}
    f="''${XDG_STATE_HOME:-$HOME/.local/state}/zse/sessions/$name"
    val=$(sed -n "s/^$key=//p" "$f" 2>/dev/null | head -n 1)
    if [[ -z $val && -z $(sed -n 's/^names=//p' "$f" 2>/dev/null) ]]; then
      case $key in
        wt)
          if [[ $name =~ ^review-.+-pr([0-9]+)$ ]]; then val=pr-''${BASH_REMATCH[1]}; else val=$name; fi
          ;;
        pr) [[ $name =~ -pr([0-9]+)$ ]] && val=''${BASH_REMATCH[1]} ;;
        ticket | slug | url) val=$name ;;
      esac
    fi
    printf '%s\n' "$val"
  '';

  # ----- Welcome banner script -----

  /**
    Prints a one-time welcome in a `ticket` / `project` / `review` / `review-doc` / `explore`
    shell pane.
    First invocation per Zellij session writes a sentinel at
    `~/.cache/zse/sessions/<name>.welcomed`; subsequent attaches skip the
    banner. `zse kill` deletes the sentinel.
  */
  zseWelcome = pkgs.writeShellScriptBin "zse-welcome" ''
    #!/bin/sh
    set -eu
    use_case="''${1:-}"
    name="''${ZELLIJ_SESSION_NAME:-}"
    [ -n "$use_case" ] || exit 0
    [ -n "$name" ] || exit 0

    # Rename the current Zellij tab to a human-friendly label from the
    # session's name keys (`zse-meta`), with the use case's icon (the same as
    # `zse pick`): `◆ PCS-123 cache-ttl`, `✓ repo PR #<n> hint`. Run on every pane start — Zellij ignores
    # a rename-tab call whose target already matches, so this is cheap and
    # idempotent.
    meta=${zseMeta}/bin/zse-meta
    hint=$($meta hint)
    case "$use_case" in
      review)
        repo=$($meta repo)
        pr=$($meta pr)
        if [ -z "$repo" ]; then
          repo=''${name#review-}
          repo=''${repo%-pr*}
        fi
        label="✓ $repo PR #$pr''${hint:+ $hint}"
        ;;
      ticket) label="◆ $($meta ticket)''${hint:+ $hint}" ;;
      project) label="▲ $($meta slug)" ;;
      explore) label="✦ $($meta slug)" ;;
      review-doc) label="¶ ''${name#*doc-}" ;;
      *) label="" ;;
    esac
    # By tab ID, found from this pane's ID: `rename-tab` renames the focused tab
    # of a client, and a session created in the background (`zse restore`,
    # `zse migrate`, a start from inside Zellij) has no client yet, so it did
    # nothing there.
    if [ -n "$label" ]; then
      tab=$(zellij action list-panes --tab --json 2>/dev/null \
        | ${pkgs.jq}/bin/jq -r --arg id "''${ZELLIJ_PANE_ID:-}" \
          '.[] | select((.is_plugin | not) and ((.id | tostring) == $id)) | .tab_id' \
        | head -n 1)
      if [ -n "$tab" ]; then
        zellij action rename-tab-by-id "$tab" "$label" 2>/dev/null || true
      else
        zellij action rename-tab "$label" 2>/dev/null || true
      fi
    fi

    dir="''${XDG_CACHE_HOME:-$HOME/.cache}/zse/sessions"
    sentinel="$dir/$name.welcomed"
    [ -f "$sentinel" ] && exit 0
    mkdir -p "$dir"
    : > "$sentinel"

    case "$use_case" in
      ticket)
        cat <<'ART'
    ┏━━━━━━━━━━━┓
    ┃  TICKET   ┃
    ┗━━━━━━━━━━━┛
    ART
        printf '→ /tktl-eng-delivery:ticket-start %s — prime ticket context (tktl-eng-delivery)\n' "$($meta ticket)"
        ;;
      project)
        cat <<'ART'
    ┏━━━━━━━━━━━┓
    ┃  PROJECT  ┃
    ┗━━━━━━━━━━━┛
    ART
        if [ -n "$($meta prompt)" ]; then
          printf '→ %s is auto-sent in the claude pane (tktl-eng-delivery)\n' "$($meta prompt)"
        else
          printf '→ /tktl-eng-delivery:project-start %s — start a new project; to join a running one: /tktl-eng-delivery:project-join <link> (tktl-eng-delivery)\n' "$($meta slug)"
        fi
        ;;
      review)
        cat <<'ART'
    ┏━━━━━━━━━━━┓
    ┃  REVIEW   ┃
    ┗━━━━━━━━━━━┛
    ART
        printf '→ ${reviewCommand} %s is auto-sent in the claude pane\n' "$($meta url)"
        printf '\033[33m! Local wrapper (review-plus@jbl-personal), not the shared tktl-eng-delivery:review. Decide: upstream or drop (SPEC #48).\033[0m\n'
        ;;
      explore)
        cat <<'ART'
    ┏━━━━━━━━━━━┓
    ┃  EXPLORE  ┃
    ┗━━━━━━━━━━━┛
    ART
        printf '→ /explore status %s is auto-sent in the claude pane (user skill)\n' "$($meta slug)"
        if [ "$($meta store)" = local ]; then
          printf 'store: %s (local, outside every repo; no worktree)\n' "''${ZSE_EXPLORE_DIR:-$HOME/.config/zse/explorations}"
        else
          printf 'store: docs/explorations/ in the worktree\n'
        fi
        ;;
      review-doc)
        cat <<'ART'
    ┏━━━━━━━━━━━━━━┓
    ┃  REVIEW DOC  ┃
    ┗━━━━━━━━━━━━━━┛
    ART
        printf '→ /tktl-eng-delivery:review-doc <url> is auto-sent in the claude pane; you write each comment (tktl-eng-delivery)\n'
        ;;
      *)
        exit 0
        ;;
    esac
  '';

  # ----- Shared pane fragments -----

  /**
    Compact bar inline in a layout's own pane tree: one row with the session
    name, the tabs (active one highlighted) and the current mode. Replaces
    the two-row `status-bar`, which shows key hints but no tabs — so the
    `project` layout's `project` / `agents` tabs were invisible. Layouts
    without explicit `tab {}` blocks declare it directly;
    `default_tab_template` only fires for layouts with tabs.
  */
  barPane = ''
    pane size=1 borderless=true {
        plugin location="zellij:compact-bar"
    }
  '';

  /**
    `zse-shell USE_CASE` — the shell pane of the ticket / project / review /
    review-doc / explore layouts. Shows the one-time welcome, then moves into
    the session's worktree before it execs zsh: every pane starts in the
    session's start directory (the main checkout), and a KDL `cwd` cannot
    read the registry, so the pane does the `cd` itself.
    - ticket / explore: `.claude/worktrees/<wt>` (zse pre-creates it; waits
      up to 30 s for `claude --worktree` when it does not);
    - review: `.claude/worktrees/pr-<n>`, which `/tktl-eng-delivery:review`
      creates after the start (waits up to 180 s; Enter skips).
    Self-check: `git rev-parse --show-toplevel` must be the worktree. If not,
    a red warning names the directory and branch the shell is really in.
  */
  zseShell = pkgs.writeShellScriptBin "zse-shell" ''
    set -uo pipefail
    use_case=''${1:-}
    ${zseWelcome}/bin/zse-welcome "$use_case" || true
    wt_name="" wait_s=0
    case $use_case in
      ticket | explore) wt_name=$(${zseMeta}/bin/zse-meta wt) wait_s=30 ;;
      review) wt_name=$(${zseMeta}/bin/zse-meta wt) wait_s=180 ;;
    esac
    if [[ -n $wt_name ]] && root=$(git rev-parse --show-toplevel 2>/dev/null); then
      wt="$root/.claude/worktrees/$wt_name"
      # Ready = a git worktree whose top level is $wt. The directory alone is
      # not enough: `git worktree add` creates it before its `.git` file, and
      # a failed (e.g. sandboxed) attempt can leave it empty while Claude
      # retries.
      wt_ready() {
        [[ -e $wt/.git ]] &&
          [[ $(git -C "$wt" rev-parse --show-toplevel 2>/dev/null) == "$(cd "$wt" 2>/dev/null && pwd -P)" ]]
      }
      if ! wt_ready; then
        echo "zse-shell: waiting for $wt (up to ''${wait_s}s, Enter skips) …"
        for ((i = 0; i < wait_s; i++)); do
          wt_ready && break
          read -rs -t 1 && break
        done
      fi
      if [[ -d $wt ]] && cd "$wt" && [[ $(git rev-parse --show-toplevel 2>/dev/null) == "$(cd "$wt" && pwd -P)" ]]; then
        branch=$(git branch --show-current 2>/dev/null)
        [[ -n $branch ]] || branch="detached $(git rev-parse --short HEAD 2>/dev/null)"
        echo "zse-shell: ✓ in worktree $wt ($branch)"
      else
        printf '\033[1;31m%s\n%s\033[0m\n' \
          "zse-shell: ✗ NOT in the worktree $wt." \
          "This shell is in $PWD on branch $(git branch --show-current 2>/dev/null). Edits here do not reach the session's worktree."
      fi
    fi
    exec zsh
  '';

  /**
    Shell pane. When `useCase` is non-null (ticket / project / review /
    review-doc / explore), the pane runs `zse-shell <useCase>`: one-time
    welcome banner, `cd` into the session's worktree, then zsh. For `code` /
    `code-resume` the pane is plain zsh — no welcome, no indirection.
  */
  mkShellPane =
    useCase:
    if useCase == null then
      ''pane name="shell"''
    else
      ''
        pane name="shell" {
            command "${zseShell}/bin/zse-shell"
            args "${useCase}"
        }
      '';

  /**
    `zse-env CMD [ARGS…]` — run CMD with the devshell of the current
    directory (the repo's `.envrc`, through nix-direnv), then exec it. Every
    command pane in the layouts starts through it: command panes do not run
    the zsh direnv hook, and the Zellij server env (from whoever ran `zse`)
    must not decide which devshell a pane gets. No `.envrc`, or a blocked
    one: CMD runs with the env it has.
  */
  zseEnv = pkgs.writeShellScriptBin "zse-env" ''
    eval "$(${pkgs.direnv}/bin/direnv export bash 2>/dev/null)"
    exec "$@"
  '';

  /**
    `zse-git [USE_CASE]` — the git pane. For `ticket` it waits (up to 30 s)
    for the session's worktree at `.claude/worktrees/<wt>` (`zse-meta wt`,
    the ticket ID), then shows only
    the ticket's commits: `tig <origin default branch>..HEAD` (origin, so a
    stale local `main` does not skew it). Every other use case shows
    `tig status` at the pane's directory. Refresh comes from tig's periodic
    mode (`~/.config/tig/config` below) — local `git status` only, never a
    fetch, so no SSH-agent / 1Password prompts.
  */
  zseGit = pkgs.writeShellScriptBin "zse-git" ''
    set -uo pipefail
    if [[ ''${1:-} == ticket ]]; then
      name=$(${zseMeta}/bin/zse-meta wt)
      root=$(git rev-parse --show-toplevel 2>/dev/null) || exec tig status
      wt="$root/.claude/worktrees/$name"
      for _ in $(seq 1 30); do
        [[ -d $wt ]] && break
        sleep 1
      done
      if [[ ! -d $wt ]]; then
        printf '\033[1;31m%s\033[0m\n' "zse-git: ✗ $wt not found after 30 s; showing the MAIN checkout's status instead"
        sleep 3
        exec tig status
      fi
      cd "$wt" || exit 1
      base=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)
      exec tig "$base..HEAD"
    fi
    exec tig status
  '';

  /**
    `zse-ci` — the review status pane of the `review` layout (roadmap #44):
    PR state, review decision, mergeable, CI, and what is new since my last
    review or comment, from `gh` only (HTTPS, no SSH, no Claude) every
    `$ZSE_CI_INTERVAL` seconds (default 30). New items are highlighted; the
    review state (new, submitted, approved, closed, merged) goes to
    `~/.cache/zse/activity/<session>.pr` for the zse picker and `zse ls`,
    and as a marker (✱ ↩ ✔ ✗ ⇥) at the end of the tab name. Keys: `r` refresh, `t` Linear ticket status
    (`claude -p`, Haiku, on demand), `q` quit (Enter restarts the pane).
    Logic in ./zse-ci.sh and ./zse-ci.jq.
  */
  zseCi = pkgs.writeShellScriptBin "zse-ci" ''
    export ZSE_META=${zseMeta}/bin/zse-meta ZSE_CI_JQ=${./zse-ci.jq} \
      JQ=${pkgs.jq}/bin/jq TIMEOUT=${pkgs.coreutils}/bin/timeout
    exec ${pkgs.bash}/bin/bash ${./zse-ci.sh} "$@"
  '';

  /**
    `zse-explore` — the exploration pane of the `explore` layout. Shows
    `<slug>.md` of the session's store: `docs/explorations/` of the session's
    worktree (`.claude/worktrees/<name>`, falling back to the repo root), or,
    for `store=local` (#82), `$ZSE_EXPLORE_DIR` (default
    `~/.config/zse/explorations`). Rendered by
    `bat` and cut to the pane height so the header, brief and goal stay in
    view. Redraws every `$ZSE_EXPLORE_INTERVAL` seconds (default 10), so
    Claude's edits show up. `q` quits; the command pane then waits for Enter.
  */
  zseExplore = pkgs.writeShellScriptBin "zse-explore" ''
    set -uo pipefail
    name=$(${zseMeta}/bin/zse-meta slug)
    wt=$(${zseMeta}/bin/zse-meta wt)
    interval=''${ZSE_EXPLORE_INTERVAL:-10}
    if [[ $(${zseMeta}/bin/zse-meta store) == local ]]; then
      dirs=("''${ZSE_EXPLORE_DIR:-$HOME/.config/zse/explorations}")
    else
      dirs=("$PWD/.claude/worktrees/$wt/docs/explorations" "$PWD/docs/explorations")
    fi
    while :; do
      file=""
      for d in "''${dirs[@]}"; do
        if [[ -f $d/$name.md ]]; then
          file=$d/$name.md
          break
        fi
      done
      clear
      rows=$(( $(tput lines 2>/dev/null || echo 40) - 2 ))
      if [[ -n $file ]]; then
        printf '%s · every %ss · q quits\n' "$(date '+%H:%M:%S')" "$interval"
        ${pkgs.bat}/bin/bat --style=plain --color=always --paging=never --language=markdown \
          --terminal-width="$(tput cols 2>/dev/null || echo 80)" "$file" | head -n "$rows"
      else
        printf 'zse-explore: no %s/%s.md yet — run /explore new in the claude pane.\n' "''${dirs[0]}" "$name"
      fi
      if read -rsn1 -t "$interval" key && [[ $key == q ]]; then
        exit 0
      fi
    done
  '';

  /**
    `zse-agents` — the agents pane of the `project` layout's `project` tab. Redraws the
    Claude sessions started under the pane's directory (the repo root, so
    ticket worktrees at `.claude/worktrees/<id>` are included) every
    `$ZSE_AGENTS_INTERVAL` seconds (default 5): state, name, kind, age,
    worktree. Source is `claude agents --json --cwd`, the only stable
    interface for agent status; `state` / `waitingFor` are shown when the
    JSON has them, else `status`. The project session itself is left out.
    `q` quits; the command pane then waits for Enter to restart it.
  */
  zseAgents = pkgs.writeShellScriptBin "zse-agents" ''
    set -uo pipefail
    self=''${ZELLIJ_SESSION_NAME:-}
    dir=$PWD
    interval=''${ZSE_AGENTS_INTERVAL:-5}
    while :; do
      if json=$(claude agents --json --cwd "$dir" 2>&1); then
        body=$(printf '%s' "$json" | ${pkgs.jq}/bin/jq -r \
          --arg self "$self" --arg dir "$dir" --argjson now "$(date +%s)" '
            map(select(.name != $self or .cwd != $dir))
            | sort_by(.startedAt)
            | .[]
            | [ (.state // .status // "-"),
                .name,
                (if .kind == "background" then "bg" else "int" end),
                (($now - (.startedAt / 1000 | floor)) as $s
                  | if $s < 3600 then "\($s / 60 | floor)m"
                    elif $s < 86400 then "\($s / 3600 | floor)h"
                    else "\($s / 86400 | floor)d" end),
                ((.cwd | capture("/\\.claude/worktrees/(?<w>[^/]+)").w) // "-"),
                (.waitingFor // "")
              ]
            | @tsv' | column -t -s $'\t')
        [[ -n $body ]] || body="no other sessions under $dir"
      else
        body="zse-agents: claude agents --json failed: $json"
      fi
      clear
      printf 'agents · %s · every %ss · q quits\n\n%s\n' \
        "$(date '+%H:%M:%S')" "$interval" "$body"
      if read -rsn1 -t "$interval" key && [[ $key == q ]]; then
        exit 0
      fi
    done
  '';

  /**
    Right-hand column shared by `code`, `project.project` and `ticket`:
    shell on top, the `zse-git` pane below. In `project` the bottom row
    splits into git (left) and `zse-agents` (right).
  */
  shellTigColumn =
    useCase:
    let
      gitPane = ''
        pane name="git" {
            command "${zseEnv}/bin/zse-env"
            args "${zseGit}/bin/zse-git" "${if useCase == null then "code" else useCase}"
        }
      '';
      bottom =
        if useCase == "project" then
          ''
            pane split_direction="vertical" {
                ${gitPane}
                pane name="agents" {
                    command "${zseEnv}/bin/zse-env"
                    args "${zseAgents}/bin/zse-agents"
                }
            }
          ''
        else
          gitPane;
    in
    ''
      pane split_direction="horizontal" {
          ${mkShellPane useCase}
          ${bottom}
      }
    '';

  /**
    Three-pane body — claude on the left, shellTigColumn on the right —
    the shape shared by `code`, `project.project` and `ticket`. `claudePane`
    is the full pane node for the Claude command (different per layout);
    `useCase` toggles the shell-pane welcome.
  */
  threePaneBody = useCase: claudePane: ''
    pane split_direction="vertical" {
        ${claudePane}
        ${shellTigColumn useCase}
    }
  '';

  /**
    Wrap a pane tree in a single-pane-tree layout with the inline compact bar
    underneath. Used by `code`, `code-resume`, `ticket` and `review`.
    `project` uses `default_tab_template` instead and does not wrap here.
  */
  mkSingleTreeLayout = body: ''
    layout {
        pane split_direction="horizontal" {
            ${body}
            ${barPane}
        }
    }
  '';

  # ----- Per-layout Claude panes -----

  /**
    `zse-claude [--own [--first-prompt TEXT]] [CLAUDE_ARGS…]` — the claude
    launcher for every interactive zse pane.

    Always adds `--remote-control "$ZELLIJ_SESSION_NAME"` (reachable from the
    account's other Remote-Control devices under the Zellij session's name)
    and `--name "$ZELLIJ_SESSION_NAME"` (shown in the prompt box, `/resume`
    picker and terminal title).

    `--own` gives the Zellij session its own conversation. The ID is the
    registry's `conv` (set by `zse migrate`), else a UUID derived from the
    session name and the pane's start directory, so it is
    stable across pane restarts and `zse stop` / `zse restore`. If a transcript
    with that ID exists, resume it; otherwise start a fresh conversation
    under that ID. `claude --continue` is not used: it resumes the most
    recent conversation in the directory, so two zse sessions in the same
    repo (e.g. a `code` session and a new `project` session) would share one
    conversation. `--resume <id>` also works when the conversation's cwd is
    a worktree (ticket), because the lookup is by ID.

    `--first-prompt TEXT` (after `--own`) sends TEXT as the first user
    message only when the conversation is new; an empty TEXT sends nothing. On resume it is dropped, so
    a stopped / restored `review` session does not run the review again.

    Colour (#42 phase 3): a new conversation starts with `/color <c>`
    (zseClaudeColor by `ZSE_USE_CASE`) as its first prompt; the transcript
    keeps it, so a resume restores it. With `--first-prompt TEXT` as well, a
    background job waits until the pane shows "Session color set to" and
    then types TEXT and Enter (`zellij action write-chars` / `send-keys`);
    it types nothing if the line does not appear within 10 min (e.g. the
    folder-trust dialog is still open). The pane ID goes to
    `~/.cache/zse/sessions/<name>.claude-pane` for `zse color`.
  */
  zseClaude = pkgs.writeShellScriptBin "zse-claude" ''
    set -euo pipefail
    name=''${ZELLIJ_SESSION_NAME:?zse-claude: run inside a Zellij session}
    # No AWS credentials for Claude (SPEC row 63): it reaches AWS only through
    # the read-only AWS MCP, which takes its profiles from the zse registry.
    unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_SECURITY_TOKEN \
      AWS_SESSION_EXPIRATION AWS_CREDENTIAL_EXPIRATION AWS_VAULT AWS_PROFILE AWS_DEFAULT_PROFILE
    base=(--remote-control "$name" --name "$name")

    if [[ ''${1:-} != --own ]]; then
      exec claude "''${base[@]}" "$@"
    fi
    shift
    first=()
    case ''${ZSE_USE_CASE:-} in
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (k: v: "  ${k}) color=${v} ;;") zseClaudeColor)}
      *) color="" ;;
    esac
    # ZSE_CONV_KEY: a second Claude pane in the same session (the shift
    # layout's support and handover tabs) gets its own conversation and its
    # own pane file; the main pane keeps `<name>.claude-pane`.
    key=''${ZSE_CONV_KEY:-}
    if [[ -n ''${ZELLIJ_PANE_ID:-} ]]; then
      cache="''${XDG_CACHE_HOME:-$HOME/.cache}/zse/sessions"
      mkdir -p "$cache"
      printf '%s\n' "$ZELLIJ_PANE_ID" >"$cache/$name.claude-pane''${key:+-$key}"
    fi
    if [[ ''${1:-} == --first-prompt ]]; then
      # An empty text (a code session without a `prompt` key) sends nothing.
      [[ -n ''${2:-} ]] && first=("$2")
      shift 2
    fi

    # Keep in sync with `_z_conv_id` in zse.zsh. `zse migrate` stores the
    # old name's ID as `conv`, so a renamed session resumes its conversation.
    id=""
    [[ -z $key ]] && id=$(${zseMeta}/bin/zse-meta conv)
    if [[ -z $id ]]; then
      h=$(printf 'zse:%s:%s%s' "$name" "$PWD" "''${key:+:$key}" | ${pkgs.coreutils}/bin/sha256sum | cut -c1-32)
      id="''${h:0:8}-''${h:8:4}-5''${h:13:3}-8''${h:17:3}-''${h:20:12}"
    fi

    # AWS MCP hint (#59): a session with AWS profiles tells Claude which
    # account(s) it is about. Read at each start, so it follows `zse aws`.
    # Done marker (#93): the session's own Claude marks the session done
    # when its task is finished; zse then stops it and offers to close it.
    sys=""
    [[ -z $key ]] && sys="This is the zse session '$name'. When its task is finished and nothing waits for the user (PRs merged or handed over, questions answered, no open question to the user), run \`zse done \"<one-line reason>\"\` once. Do not run it while work or a question is open. If the user goes on after that, the marker expires by itself."
    aws=$(${zseMeta}/bin/zse-meta aws_profile)
    if [[ -n $aws ]]; then
      sys+="''${sys:+ }This zse session's AWS profiles: ''${aws//,/, }. For the aws-mcp tools, name aws_profile on every call: the *.core-admin-read profile of the account the task is about (a write profile maps to its .core-admin-read sibling). Take the account from the ticket, the PR or this list. When it is not clear, ask the user; do not guess. The MCP is read-only; writes stay with the user."
    fi
    [[ -n $sys ]] && base+=(--append-system-prompt "$sys")

    shopt -s nullglob
    transcripts=("''${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$id".jsonl)
    if ((''${#transcripts[@]})); then
      exec claude "''${base[@]}" --resume "$id" "$@"
    fi
    if [[ -n $color ]]; then
      if ((''${#first[@]})) && [[ -n ''${ZELLIJ_PANE_ID:-} ]]; then
        (
          pane=$ZELLIJ_PANE_ID
          for _ in $(seq 1200); do
            sleep 0.5
            if zellij action dump-screen --pane-id "$pane" 2>/dev/null | grep -q 'Session color set to'; then
              sleep 0.5
              zellij action write-chars --pane-id "$pane" "''${first[0]}"
              sleep 0.3
              zellij action send-keys --pane-id "$pane" Enter
              exit 0
            fi
          done
        ) </dev/null >/dev/null 2>&1 &
      fi
      first=("/color $color")
    fi
    exec claude "''${base[@]}" --session-id "$id" "$@" "''${first[@]}"
  '';

  /**
    Interactive claude pane for a use case. It exports `ZSE_USE_CASE=<useCase>`
    for zse's own scripts and, for the use cases the delivery plugins know
    (`project`, `ticket`, `review`, `review-doc`), `DELIVERY_SESSION=<useCase>`:
    the plugins' SessionStart hooks key off it (the `project` hook injects the
    project-session ground rules). It runs `zse-claude` with
    `args` (already KDL-string-escaped). One shell wraps the exec so
    `$ZELLIJ_SESSION_NAME`, which Zellij sets per pane at session creation,
    interpolates at pane start — ticket / review sessions share one layout
    file and each sees its own name.
  */
  mkClaudePane = useCase: mkClaudePaneWith { inherit useCase; };

  /**
    `mkClaudePane` with options: `env` (extra `NAME=value` exports, e.g.
    `ZSE_CONV_KEY=support` for a second Claude pane with its own
    conversation) and `attrs` (pane attributes, e.g. `size="45%"`).
  */
  mkClaudePaneWith =
    {
      useCase,
      env ? "",
      attrs ? "",
    }:
    args:
    let
      delivery =
        if
          builtins.elem useCase [
            "project"
            "ticket"
            "review"
            "review-doc"
          ]
        then
          " DELIVERY_SESSION=${useCase}"
        else
          "";
    in
    ''
      pane name="claude" ${attrs} {
          command "sh"
          args "-c" "export ZSE_USE_CASE=${useCase}${delivery}${
            lib.optionalString (env != "") " ${env}"
          }; exec ${zseEnv}/bin/zse-env ${zseClaude}/bin/zse-claude ${args}"
      }
    '';

  # Code: the registry's `prompt` key, if set, is the first prompt (the
  # weekly picker-rules check of zse sets it; roadmap #61).
  codeClaudePane = mkClaudePane "code" ''--own --first-prompt \"$(${zseMeta}/bin/zse-meta prompt)\"'';
  codeResumeClaudePane = mkClaudePane "code" "--resume";
  # Project: the registry's `prompt` key (set by `zse --join LINK`) is the
  # first prompt: `/tktl-eng-delivery:project-join LINK`. Empty sends nothing.
  projectClaudePane = mkClaudePane "project" ''--own --first-prompt \"$(${zseMeta}/bin/zse-meta prompt)\"'';
  dailyClaudePane = mkClaudePane "daily" "--own";
  # Ticket: the worktree is the ticket ID (`zse-meta wt`), not the session name.
  ticketClaudePane = mkClaudePane "ticket" ''--own --worktree \"$(${zseMeta}/bin/zse-meta wt)\"'';
  # `reviewCommand` (see above) with its explicit namespace, so the command
  # stays unambiguous: other plugins have their own `review`.
  # `--first-prompt`: the review runs on the first start only; a restored
  # session resumes its conversation.
  # The PR URL from the registry (`zse-meta url`; old-style sessions: the
  # `review-<repo>-pr<n>` name, which the command also accepts).
  reviewClaudePane = mkClaudePane "review" ''--own --first-prompt \"${reviewCommand} $(${zseMeta}/bin/zse-meta url)\"'';
  # Review-doc: `/tktl-eng-delivery:review-doc <url>` on the first start, URL from the registry.
  reviewDocClaudePane = mkClaudePane "review-doc" ''--own --first-prompt \"/tktl-eng-delivery:review-doc $(${zseMeta}/bin/zse-meta url)\"'';
  # Explore: own conversation in the slug's worktree (repo store) or the start
  # directory (local store, no `wt`, #82); `/explore status` on the first start
  # only, so every new session opens with goal, iteration and budget. The slug
  # and worktree names have no spaces, so the unquoted `--worktree` split is safe.
  exploreClaudePane = mkClaudePane "explore" ''--own --first-prompt \"/explore status $(${zseMeta}/bin/zse-meta slug)\" $(w=$(${zseMeta}/bin/zse-meta wt); [ -n \"$w\" ] && printf -- '--worktree %s' \"$w\")'';

  # ----- Shift (roadmap #55) -----

  # The shift Claude panes: release (the session's main conversation),
  # support and handover (own conversations, ZSE_CONV_KEY). The brief
  # commands of the `shift` plugin run on the first start only; the
  # handover command (/shift:shift-handover) runs from the zse-handover pane
  # (`g` headless, `a` in this pane) or by hand at the end of the shift.
  shiftClaudePane = mkClaudePaneWith {
    useCase = "shift";
    attrs = ''size="45%"'';
  } ''--own --first-prompt \"/shift:rm-brief\"'';
  shiftSupportClaudePane = mkClaudePaneWith {
    useCase = "shift";
    env = "ZSE_CONV_KEY=support";
    attrs = ''size="45%"'';
  } ''--own --first-prompt \"/shift:sh-brief\"'';
  shiftHandoverClaudePane = mkClaudePaneWith {
    useCase = "shift";
    env = "ZSE_CONV_KEY=handover";
    attrs = ''size="45%"'';
  } "--own";

  /**
    `zse-handover` — the handover pane of the `shift` layout: the week's
    facts from the other panes' files (incident timelines, release runs and
    problems, cover requests, SH requests, notes) and the handover draft
    (`g`: `claude -p` with `/shift:shift-handover --print`, read-only
    tools), `c` copy, `s` Slack draft after y/N (never a send). Dimmed with
    `g` / `s` locked when you have neither role. Logic in ./zse-handover.sh.
  */
  zseHandover = pkgs.writeShellScriptBin "zse-handover" ''
    export JQ=${pkgs.jq}/bin/jq TIMEOUT=${pkgs.coreutils}/bin/timeout
    exec ${pkgs.bash}/bin/bash ${./zse-handover.sh} "$@"
  '';

  /**
    `zse-release` — the release pane of the `shift` layout: release clock,
    pipeline board (the pipeline repo's pages data and gh), pending QA,
    problem list by priority, dispatch keys after a y/N (only as RM). Every
    60 s on weekdays from the canary hour to the cut-off, else every 5 min.
    Repos, workflows and times come from the work file (ZSE_REL_*). Logic
    in ./zse-release.sh and ./zse-release.jq; tips in
    ~/.config/zse/tips/release (ZSE_TIPS_ROOT), else ./zse-tips/release.
  */
  zseRelease = pkgs.writeShellScriptBin "zse-release" ''
    export ZSE_RELEASE_JQ=${./zse-release.jq} ZSE_SOURCE=${zseSource} ZSE_TIPS_REPO=${./zse-tips} \
      ZSE_SHIFT_COVER=${zseShiftCover}/bin/zse-shift-cover \
      JQ=${pkgs.jq}/bin/jq TIMEOUT=${pkgs.coreutils}/bin/timeout UNZIP=${pkgs.unzip}/bin/unzip
    exec ${pkgs.bash}/bin/bash ${./zse-release.sh} "$@"
  '';

  /**
    `zse-shift-cover request | list | accept ID | decline ID | cancel ID` —
    incident.io cover requests for the shift roles, through `claude -p`
    (Haiku) with only the cover-request tools. `list` writes
    `~/.cache/zse/shift/covers.json`; the other subcommands print the exact
    action and ask y/N first. Used by zse-release, `zse shift cover` and
    zse-sh. Logic in ./zse-shift-cover.sh.
  */
  zseShiftCover = pkgs.writeShellScriptBin "zse-shift-cover" ''
    export ZSE_SOURCE=${zseSource} JQ=${pkgs.jq}/bin/jq TIMEOUT=${pkgs.coreutils}/bin/timeout
    exec ${pkgs.bash}/bin/bash ${./zse-shift-cover.sh} "$@"
  '';

  /**
    `zse-inc [choose [ID|none|auto] | claude | timeline | shell]` — the
    `incident` tab of the `shift` layout (roadmap #55, step 2): the status
    pane (severity, status, roles, alerts, open actions, the update timer;
    one cached Haiku call with read-only incident.io tools every 60 s while
    the incident is open), the incident's own Claude conversation
    (`ZSE_CONV_KEY=inc-<id>`, first prompt `/shift:incident-lead <id>`), the
    timeline file and a shell with the AWS read profile hint. `zse shift
    incident` calls `choose`. Logic in ./zse-inc.sh.
  */
  zseInc = pkgs.writeShellScriptBin "zse-inc" ''
    export JQ=${pkgs.jq}/bin/jq TIMEOUT=${pkgs.coreutils}/bin/timeout \
      ZSE_CLAUDE="${zseEnv}/bin/zse-env ${zseClaude}/bin/zse-claude"
    exec ${pkgs.bash}/bin/bash ${./zse-inc.sh} "$@"
  '';

  /**
    `zse-notify [--sticky] [--sound] [--session NAME] --title T --message M`
    — one macOS notification for zse (roadmap #79, #80): `alerter` when it
    is installed (concinnity, ./alerter.nix), in the background; a click
    runs `zse switch NAME`. Else an osascript banner and a zse log line.
    Logic in ./zse-notify.sh.
  */
  zseNotify = pkgs.writeShellScriptBin "zse-notify" ''
    export ZSE_SOURCE=${zseSource}
    exec ${pkgs.bash}/bin/bash ${./zse-notify.sh} "$@"
  '';

  /**
    `zse-hib tick | plan` — automatic hibernation of zse sessions (roadmap
    #79): the zse agent runs `zse-hib tick` every 5 min (installed only when
    the agent is enabled). It stops sessions that do not need a running
    Claude (`ZSE_HIBERNATE`: dry by default, on, off), watches stopped
    reviews and tickets for news (alerts through zse-notify), lists done
    (#93), merged or closed sessions for the picker's close row, and kills
    done sessions after `ZSE_DONE_KILL_DAYS` (0: never). `plan` prints what
    a tick would decide now. Logic in ./zse-hib.sh; the facts come from
    `_z_hib_facts` in ./zse.zsh.
  */
  zseHib = pkgs.writeShellScriptBin "zse-hib" ''
    export JQ=${pkgs.jq}/bin/jq ZSE_CI_JQ=${./zse-ci.jq} ZSE_SOURCE=${zseSource} \
      ZSE_NOTIFY=${zseNotify}/bin/zse-notify
    exec ${pkgs.bash}/bin/bash ${./zse-hib.sh} "$@"
  '';

  /**
    `zse-friction` — the friction collector and triage store (roadmap #83):
    reads the new lines of every Claude transcript (`~/.claude/projects`),
    records failures and corrections as events, groups them by signature,
    and keeps a state per group for the weekly `/friction` triage. The zse
    agent runs `zse-friction tick` (a scan once a day); `report`, `show`,
    `set` and `triaged` are for the triage. Logic in ./zse-friction.sh and
    ./zse-friction.jq.
  */
  zseFriction = pkgs.writeShellScriptBin "zse-friction" ''
    export JQ=${pkgs.jq}/bin/jq AWK=${pkgs.gawk}/bin/gawk FIND=${pkgs.findutils}/bin/find \
      ZSE_FRICTION_JQ=${./zse-friction.jq}
    exec ${pkgs.bash}/bin/bash ${./zse-friction.sh} "$@"
  '';

  /**
    `zse-radar` — the `radar` tab of the `oncall` layout (roadmap #80,
    step 1): pages to you, open incidents and firing alerts in one list,
    from one cached Haiku call with read-only incident.io tools (every 60 s
    on call, 5 min otherwise). Reuses the helpers of ./zse-inc.sh. Logic in
    ./zse-radar.sh.
  */
  zseRadar = pkgs.writeShellScriptBin "zse-radar" ''
    export JQ=${pkgs.jq}/bin/jq TIMEOUT=${pkgs.coreutils}/bin/timeout \
      ZSE_INC_SH=${./zse-inc.sh} ZSE_SOURCE=${zseSource} \
      ZSE_NOTIFY=${zseNotify}/bin/zse-notify
    exec ${pkgs.bash}/bin/bash ${./zse-radar.sh} "$@"
  '';

  # The on-call Claude pane (roadmap #80): the session's conversation; its
  # first prompt (first start only) is a one-screen brief of the radar data.
  oncallClaudePane =
    mkClaudePaneWith
      {
        useCase = "oncall";
        attrs = ''size="40%"'';
      }
      ''--own --first-prompt \"Read only: change nothing in incident.io or Slack and post nothing. Give me a one-screen on-call brief from the radar data in ~/.cache/zse/oncall/radar.json (written by the zse-radar pane on the right, about a minute after the start): pages to me, incidents I am in, other open incidents by severity, firing alerts without an incident. End with what needs me now.\"'';

  /**
    `zse-tips TAB` — the tips pane under a shift list. Shows
    `<TAB>/<class>.md` (rendered by `bat`) for the problem that the list
    pane wrote to `~/.cache/zse/shift/<session>.<TAB>.tip` (class TAB text):
    from your tips (ZSE_TIPS_ROOT, default ~/.config/zse/tips), else from
    the repo's examples (./zse-tips). Checks every 2 s; `q` quits.
  */
  zseTips = pkgs.writeShellScriptBin "zse-tips" ''
        set -uo pipefail
        tab=''${1:-release}
        cache=''${ZSE_SHIFT_CACHE:-''${XDG_CACHE_HOME:-$HOME/.cache}/zse/shift}
        sel="$cache/''${ZELLIJ_SESSION_NAME:-shift}.$tab.tip"
        mine=''${ZSE_TIPS_ROOT:-''${XDG_CONFIG_HOME:-$HOME/.config}/zse/tips}
        repo=${./zse-tips}
        last="-"
        while :; do
          cur=$(cat "$sel" 2>/dev/null)
          if [[ $cur != "$last" ]]; then
            last=$cur
            cls=''${cur%%$'	'*} text=''${cur#*$'	'}
            clear
            rows=$(($(tput lines 2>/dev/null || echo 40) - 1))
            root=$mine
            [[ -r $root/$tab/$cls.md ]] || root=$repo
            if [[ -z $cls ]]; then
              printf '[2mtips · no problem selected[0m
    '
            elif [[ -r $root/$tab/$cls.md ]]; then
              printf '[1mtip[0m · %s
    ' "$text"
              ${pkgs.bat}/bin/bat --style=plain --color=always --paging=never --language=markdown             --terminal-width="$(tput cols 2>/dev/null || echo 80)" "$root/$tab/$cls.md" | head -n "$((rows - 1))"
            else
              printf '[2mtips · no tip for %s yet[0m
    ' "$cls"
            fi
          fi
          if read -rsn1 -t 2 key && [[ $key == q ]]; then exit 0; fi
        done
  '';

  /**
    `zse-sh` — the support pane of the `shift` layout: pages, incidents,
    missed pages, cover requests, SH requests and triage tickets with SLA in
    one list by priority. Data from read-only `claude -p` (Haiku) calls to
    incident.io, Slack and Linear, cached; macOS notifications once per item
    while you are SH. Work values ZSE_SH_* (see zse-work.example.zsh). Logic
    in ./zse-sh.sh and ./zse-sh.jq; tips in ~/.config/zse/tips/support
    (ZSE_TIPS_ROOT), else ./zse-tips/support.
  */
  zseSh = pkgs.writeShellScriptBin "zse-sh" ''
    export ZSE_SH_JQ=${./zse-sh.jq} ZSE_RELEASE_JQ=${./zse-release.jq} ZSE_SOURCE=${zseSource} \
      ZSE_TIPS_REPO=${./zse-tips} ZSE_SHIFT_COVER=${zseShiftCover}/bin/zse-shift-cover \
      JQ=${pkgs.jq}/bin/jq TIMEOUT=${pkgs.coreutils}/bin/timeout
    exec ${pkgs.bash}/bin/bash ${./zse-sh.sh} "$@"
  '';

  /**
    `zse-shift-notes` — the shell of the `handover` tab: creates the week's
    notes file `~/.local/state/zse/shift/<session>.md` when missing, prints
    its path, then runs zsh.
  */
  zseShiftNotes = pkgs.writeShellScriptBin "zse-shift-notes" ''
    name=''${ZELLIJ_SESSION_NAME:-shift}
    dir="''${XDG_STATE_HOME:-$HOME/.local/state}/zse/shift"
    mkdir -p "$dir"
    [[ -e $dir/$name.md ]] || printf '# Shift notes %s\n\n' "$name" >"$dir/$name.md"
    printf 'notes: %s\nClaude (left) adds to it when you ask; g in the pane above drafts the handover post.\n' "$dir/$name.md"
    exec zsh
  '';

  /**
    Task-list pane for the `daily` layout. Runs the repo's own
    `scripts/tasks-pane` (the daily-tasks fzf picker: open tasks across all
    daily notes, keys to tick / drop). The script owns all vault logic; this
    layout only places it. Falls back to a hint + plain zsh when the script
    is missing, so the layout still opens in any repo.
  */
  tasksPane = ''
    pane name="tasks" size="40%" {
        command "sh"
        args "-c" "[ -x scripts/tasks-pane ] && exec ${zseEnv}/bin/zse-env scripts/tasks-pane; echo 'zse daily: no executable scripts/tasks-pane in this repo'; exec zsh"
    }
  '';

in
{
  imports = [
    {
      options.custom.zse.agent.enable = lib.mkEnableOption ''
        the zse background agent: a launchd agent that runs `zse agent tick`
        every 5 min (resource stats for `zse stats`, roadmap #78; the
        hibernation hook of #79). macOS only
      '';
    }
  ];

  # The zse background agent (roadmap #78), on hosts that enable it. PATH:
  # launchd's default has no Nix profiles, and the tick calls zellij, gh
  # and claude (the stale refresh before `zse-hib`). ZELLIJ_SOCKET_DIR: the
  # same as in a shell (home.sessionVariables below), so that the agent
  # sees the sessions (`zse-hib` lists and stops them).
  launchd.agents.zse-agent = lib.mkIf config.custom.zse.agent.enable {
    enable = true;
    config = {
      Label = "com.juliusblank.zse-agent";
      ProgramArguments = [
        "${zseAgent}/bin/zse-agent"
        "tick"
      ];
      StartInterval = 300;
      RunAtLoad = true;
      ProcessType = "Background";
      LowPriorityIO = true;
      EnvironmentVariables = {
        PATH = lib.concatStringsSep ":" [
          "${config.home.profileDirectory}/bin"
          "/run/current-system/sw/bin"
          "/nix/var/nix/profiles/default/bin"
          "/usr/bin"
          "/bin"
          "/usr/sbin"
          "/sbin"
        ];
        ZELLIJ_SOCKET_DIR = "${config.home.homeDirectory}/.cache/zj";
      };
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/zse-agent.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/zse-agent.log";
    };
  };

  # Zellij terminal multiplexer — one session per project / Claude workflow.
  #
  # Use-case layouts (see docs/usage/zellij.md for the long form):
  #
  #   code     — default. claude (own conversation) · shell · tig status · compact bar.
  #   project  — tabs: project (code shape, own conversation; git row split
  #              with the `zse-agents` status pane) + full-screen
  #              `claude agents --cwd <repo>`. Status via
  #              `default_tab_template`. Project shell shows a one-time
  #              `/tktl-eng-delivery:project-start` welcome banner.
  #   ticket   — `claude --worktree <ID>` · shell · tig. Session name
  #              `tkt-<ID>-<hint>`; worktree `.claude/worktrees/<ID>` from
  #              the delivery plugin's `worktree.sh` (zse's own fallback).
  #              Shell shows a one-time `/tktl-eng-delivery:ticket-start` banner.
  #   review   — `zse-claude --own --first-prompt "<reviewCommand> <PR URL>"` ·
  #              shell · CI pane (`zse-ci`, no tig). Session name
  #              `rev-<repo>-<n>-<hint>` from a PR URL. The review command
  #              auto-fires on the first start only; a restored session
  #              resumes. The shell shows a one-time banner.
  #   review-doc — `zse-claude --own --first-prompt "/tktl-eng-delivery:review-doc <url>"` ·
  #              shell (no tig, no CI). Session name `doc-<title>-<id8>` from a
  #              Notion URL, or `doc-<repo>-<n>` from a PR URL. The command
  #              interviews the user for each comment (tktl-eng-delivery).
  #   daily    — claude (own conversation) · tasks pane (`scripts/tasks-pane` from
  #              the daily-tasks repo: fzf over open tasks, tick in place).
  #   shift    — one session per ISO week (`shift-2026w49`), tabs release
  #              (claude · zse-release · tips · shell), support (claude ·
  #              zse-sh · tips · shell), incident (claude per incident ·
  #              zse-inc · timeline · shell) and handover (claude ·
  #              zse-handover · notes shell).
  #   oncall   — one session per ISO week (`oncall-2026w49`) in $HOME, tabs
  #              radar (claude · zse-radar · shell) and incident (the shift
  #              layout's incident tab; the choice is shared).
  #   explore  — explorations (docs/SPEC.md → Explorations). Session name
  #              `exp-<slug>`; repo store: worktree `.claude/worktrees/<slug>` on
  #              branch `explore/<slug>`; local store (#82): no worktree. claude (`/explore status <slug>` on
  #              the first start) · shell · exploration pane (`zse-explore`).
  #
  # Name keys (ticket, PR, slug, worktree, URL, …) live in the zse registry;
  # panes read them with `zse-meta` (old-style names: parsed from the name).
  #
  # Welcome banners are a one-shot per session — a sentinel at
  # `~/.cache/zse/sessions/<name>.welcomed` suppresses the banner on resume.
  # `zse kill` deletes the sentinel so a reused session name re-welcomes.
  #
  # `code-resume` is a `--resume`-picker variant (`zse -l code-resume`).
  #
  # Zsh integration stays off deliberately — auto-attach misbehaves inside
  # Claude Code's PTY and nested shells.
  programs.zellij = {
    enable = true;
    enableZshIntegration = false;
    # Config is written out of band at `.config/zellij/config.kdl` below so we
    # can carry a `keybinds` block (the `settings` → KDL converter does not
    # cleanly model Zellij's `bind "<key>" { Action "arg" { attr v; } }`
    # shape; a hand-written KDL fragment is simpler and surfaces changes
    # right in the diff).
  };

  home = {
    # Zellij >= 0.45 puts sockets in `$TMPDIR/zellij-<uid>/contract_version_1/`
    # (80 chars on macOS). The macOS socket path limit is 104, so session names
    # were capped at 24 chars (`review-acme-services-pr20650` failed with
    # "must be less than 0 characters"). A short, private dir allows ~55.
    # Changing it hides running sessions from the new client: `zse stop` them
    # before the deploy, `zse restore` after.
    sessionVariables.ZELLIJ_SOCKET_DIR = "$HOME/.cache/zj";

    # Ctrl-Space opens the zse picker (keybinds above). macOS uses the same key for
    # "Select the previous input source" (symbolic hotkey 60) and takes it before
    # the terminal sees it as soon as there is more than one keyboard layout. Turn
    # that one shortcut off (macOS only); switch layouts with the Globe key or the
    # menu bar. `-dict-add` changes only entry 60 and keeps all other shortcuts.
    activation.zsePickerKey = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        plist="$HOME/Library/Preferences/com.apple.symbolichotkeys.plist"
        state=$(/usr/libexec/PlistBuddy -c "Print :AppleSymbolicHotKeys:60:enabled" "$plist" 2>/dev/null || true)
        if [ "$state" != false ]; then
          $DRY_RUN_CMD /usr/bin/defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 \
            '<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>262144</integer></array><key>type</key><string>standard</string></dict></dict>'
          $DRY_RUN_CMD /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true
        fi
      ''
    );

    packages = [
      pkgs.tig
      zseWelcome
      zseClaude
      zseGit
      zseCi
      zseExplore
      zseAgents
      zseRelease
      zseShiftCover
      zseInc
      zseRadar
      zseNotify
      zseAgent
      zseFriction
      zseTips
      zseSh
      zseShiftNotes
      zseHandover
      zseEnv
      zseMeta
      zseShell
      zsePick
    ]
    # Automatic hibernation (#79) runs only from the agent's tick.
    ++ lib.optional config.custom.zse.agent.enable zseHib;

    file = {
      # ----- Config -----

      # The default config (sessions without a shade); see mkZellijConfig.
      ".config/zellij/config.kdl".text = mkZellijConfig "ghostty-0x96f" "";

      # tig: periodic refresh, so the git pane follows Claude's edits and
      # commits without a manual `R`. Local `git status` only (no fetch).
      ".config/tig/config".text = ''
        set refresh-mode = periodic
        set refresh-interval = 5
      '';

      # ----- Use-case layouts -----

      ".config/zellij/layouts/code.kdl".text = mkSingleTreeLayout (threePaneBody null codeClaudePane);

      ".config/zellij/layouts/code-resume.kdl".text = mkSingleTreeLayout (
        threePaneBody null codeResumeClaudePane
      );

      ".config/zellij/layouts/ticket.kdl".text = mkSingleTreeLayout (
        threePaneBody "ticket" ticketClaudePane
      );

      # Review: claude + (shell over the CI pane). No tig — review is
      # read-first; the CI status is what a reviewer needs next to the diff.
      ".config/zellij/layouts/review.kdl".text = mkSingleTreeLayout ''
        pane split_direction="vertical" {
            ${reviewClaudePane}
            pane split_direction="horizontal" {
                ${mkShellPane "review"}
                pane name="ci" {
                    command "${zseEnv}/bin/zse-env"
                    args "${zseCi}/bin/zse-ci"
                }
            }
        }
      '';

      # Review-doc: claude + shell. No tig, no CI — the doc is in Notion or in
      # the PR; the interview happens in the claude pane.
      ".config/zellij/layouts/review-doc.kdl".text = mkSingleTreeLayout ''
        pane split_direction="vertical" {
            ${reviewDocClaudePane}
            ${mkShellPane "review-doc"}
        }
      '';

      # Explore: claude + (shell over the exploration file). No tig — the
      # exploration file is what matters next to the conversation.
      ".config/zellij/layouts/explore.kdl".text = mkSingleTreeLayout ''
        pane split_direction="vertical" {
            ${exploreClaudePane}
            pane split_direction="horizontal" {
                ${mkShellPane "explore"}
                pane name="exploration" size="65%" {
                    command "${zseExplore}/bin/zse-explore"
                }
            }
        }
      '';

      # Daily: claude + the daily-tasks task picker. No shell / tig — the
      # vault is committed by `/eod`, and ticks happen in the tasks pane.
      ".config/zellij/layouts/daily.kdl".text = mkSingleTreeLayout ''
        pane split_direction="vertical" {
            ${dailyClaudePane}
            ${tasksPane}
        }
      '';

      # Project uses `default_tab_template` so the compact bar renders in both
      # tabs. `focus=true` on the project tab makes it the default on session open.
      ".config/zellij/layouts/project.kdl".text = ''
        layout {
            default_tab_template {
                children
                ${barPane}
            }
            tab name="project" focus=true {
                ${threePaneBody "project" projectClaudePane}
            }
            tab name="agents" {
                pane {
                    command "sh"
                    args "-c" "exec ${zseEnv}/bin/zse-env claude agents --cwd \"$PWD\""
                }
            }
        }
      '';

      # Shift (roadmap #55): one session per week, tabs release, support,
      # incident, handover. Each tab: Claude left (45 %), the list, its tips
      # (incident: the timeline) and a shell right.
      ".config/zellij/layouts/shift.kdl".text = ''
        layout {
            default_tab_template {
                children
                ${barPane}
            }
            tab name="release" focus=true {
                pane split_direction="vertical" {
                    ${shiftClaudePane}
                    pane split_direction="horizontal" {
                        pane name="release" size="55%" {
                            command "${zseRelease}/bin/zse-release"
                        }
                        pane name="tips" size="25%" {
                            command "${zseTips}/bin/zse-tips"
                            args "release"
                        }
                        pane name="shell"
                    }
                }
            }
            tab name="support" {
                pane split_direction="vertical" {
                    ${shiftSupportClaudePane}
                    pane split_direction="horizontal" {
                        pane name="support" size="55%" {
                            command "${zseSh}/bin/zse-sh"
                        }
                        pane name="tips" size="25%" {
                            command "${zseTips}/bin/zse-tips"
                            args "support"
                        }
                        pane name="shell"
                    }
                }
            }
            tab name="incident" {
                pane split_direction="vertical" {
                    pane name="claude" size="45%" {
                        command "sh"
                        args "-c" "export ZSE_USE_CASE=shift; exec ${zseInc}/bin/zse-inc claude"
                    }
                    pane split_direction="horizontal" {
                        pane name="incident" size="45%" {
                            command "${zseInc}/bin/zse-inc"
                        }
                        pane name="timeline" size="30%" {
                            command "${zseInc}/bin/zse-inc"
                            args "timeline"
                        }
                        pane name="shell" {
                            command "${zseInc}/bin/zse-inc"
                            args "shell"
                        }
                    }
                }
            }
            tab name="handover" {
                pane split_direction="vertical" {
                    ${shiftHandoverClaudePane}
                    pane split_direction="horizontal" {
                        pane name="handover" size="65%" {
                            command "${zseHandover}/bin/zse-handover"
                        }
                        pane name="notes" {
                            command "${zseShiftNotes}/bin/zse-shift-notes"
                        }
                    }
                }
            }
        }
      '';

      # On call (roadmap #80): one session per week, tabs radar and
      # incident. radar: Claude left (40 %), zse-radar (70 %) and a shell
      # right. incident: the shift layout's incident tab (zse-inc).
      ".config/zellij/layouts/oncall.kdl".text = ''
        layout {
            default_tab_template {
                children
                ${barPane}
            }
            tab name="radar" focus=true {
                pane split_direction="vertical" {
                    ${oncallClaudePane}
                    pane split_direction="horizontal" {
                        pane name="radar" size="70%" {
                            command "${zseRadar}/bin/zse-radar"
                        }
                        pane name="shell"
                    }
                }
            }
            tab name="incident" {
                pane split_direction="vertical" {
                    pane name="claude" size="45%" {
                        command "sh"
                        args "-c" "export ZSE_USE_CASE=oncall; exec ${zseInc}/bin/zse-inc claude"
                    }
                    pane split_direction="horizontal" {
                        pane name="incident" size="45%" {
                            command "${zseInc}/bin/zse-inc"
                        }
                        pane name="timeline" size="30%" {
                            command "${zseInc}/bin/zse-inc"
                            args "timeline"
                        }
                        pane name="shell" {
                            command "${zseInc}/bin/zse-inc"
                            args "shell"
                        }
                    }
                }
            }
        }
      '';

      # ----- Theme -----

      # Zellij theme matched to the Ghostty "0x96f" theme (see home/ghostty.nix
      # and mkZellijTheme), as a theme file so config.kdl just names it.
      ".config/zellij/themes/ghostty-0x96f.kdl".text = mkZellijTheme "ghostty-0x96f" [
        171
        224
        71
      ];
    }
    // zseShadeConfigs;
  };

  # The zse CLI (zse / zse ls|stop|kill|restore|switch, deprecated zsek /
  # zss / zsep, completion) lives in ./zse.zsh — plain zsh, no Nix escaping.
  # zsePrelude sets `ZSE_REPO_SHORT` (zseRepoShort) and the tool paths
  # before it.
  programs.zsh.initContent = zsePrelude;
}
