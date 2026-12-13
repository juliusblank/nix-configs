{
  config,
  lib,
  pkgs,
  ...
}:

# Archidekt MCP server for Claude Desktop (roadmap #74, docs/SPEC.md
# "Archidekt MCP for Claude Desktop", docs/usage/archidekt-mcp.md).
let
  cfg = config.custom.archidektMcp;

  /**
    `command-tower-mcp`, the community stdio MCP server for Archidekt decks and
    Scryfall card search.

    Pinned to a reviewed commit, because the server receives the Archidekt
    password: 008fab5 (2026-10-10), reviewed 2026-12-13 — the credentials go
    only to `archidekt.com/api/rest-auth/login/`, other traffic only to
    `api.scryfall.com`; no child processes, no telemetry. Review the source
    again before every pin update.

    `--ignore-scripts`: the declared but unused `puppeteer` would download
    Chrome at install time; no code imports puppeteer or its stealth plugin.
  */
  commandTowerMcp = pkgs.buildNpmPackage {
    pname = "command-tower-mcp";
    version = "1.0.0-unstable-2026-10-10";

    src = pkgs.fetchFromGitHub {
      owner = "domainellipticlanguage";
      repo = "command-tower-mcp";
      rev = "008fab5edcf47db8e1ab92f16964d68059e023d6";
      hash = "sha256-rOkK3YUC624tvhQhCIBmhmBSFuNP5W32TeVJ1jL0K5s=";
    };

    npmDepsHash = "sha256-XVFcHyTceu3FCrzKLdWE/j/7vc/f6xXLFawJok68UV4=";
    npmFlags = [ "--ignore-scripts" ];
    dontNpmBuild = true;

    meta = {
      description = "MCP server for Archidekt deck building with Scryfall card search";
      homepage = "https://github.com/domainellipticlanguage/command-tower-mcp";
      license = lib.licenses.mit;
      mainProgram = "command-tower-mcp";
    };
  };

  /**
    `archidekt-mcp` — reads the Archidekt login from 1Password and starts the
    server. Absolute store paths only: Claude Desktop starts it without the
    shell `PATH`. A locked 1Password (or a missing item) stops it with a
    message that says so; Claude Desktop shows it in the server log.
  */
  archidektMcp = pkgs.writeShellApplication {
    name = "archidekt-mcp";
    text = ''
      op=${pkgs._1password-cli}/bin/op
      item=${lib.escapeShellArg cfg.item}
      if ! ARCHIDEKT_USERNAME=$("$op" read "$item/username") \
        || ! ARCHIDEKT_PASSWORD=$("$op" read "$item/password"); then
        echo "archidekt-mcp: cannot read $item/{username,password} from 1Password." >&2
        echo "archidekt-mcp: unlock 1Password (and check that the item exists), then restart Claude Desktop." >&2
        exit 1
      fi
      export ARCHIDEKT_USERNAME ARCHIDEKT_PASSWORD
      exec ${lib.getExe commandTowerMcp}
    '';
  };

  configFile = "${config.home.homeDirectory}/Library/Application Support/Claude/claude_desktop_config.json";
in
{
  options.custom.archidektMcp = {
    enable = lib.mkEnableOption "the Archidekt MCP server (command-tower-mcp) in Claude Desktop";

    item = lib.mkOption {
      type = lib.types.str;
      default = "op://Private/Archidekt";
      description = "1Password item with the fields `username` and `password` (a password used only for Archidekt).";
    };

    serverName = lib.mkOption {
      type = lib.types.str;
      default = "command-tower";
      description = "Key of the server under `mcpServers` in claude_desktop_config.json.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ archidektMcp ];

    # Claude Desktop rewrites its config file at runtime: merge the one entry
    # with jq, keep every other key, and write only when the entry differs.
    home.activation.archidektMcpRegister = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      cfgfile=${lib.escapeShellArg configFile}
      want=/etc/profiles/per-user/$USER/bin/archidekt-mcp
      jq=${pkgs.jq}/bin/jq
      name=${lib.escapeShellArg cfg.serverName}
      if [[ -s $cfgfile ]]; then
        have=$($jq -r --arg n "$name" '.mcpServers[$n].command // ""' "$cfgfile" 2>/dev/null) || {
          echo "archidekt-mcp: $cfgfile is not valid JSON; not changed" >&2
          have=$want
        }
      else
        have=""
      fi
      if [[ $have != "$want" ]]; then
        if ! new=$({ [[ -s $cfgfile ]] && cat "$cfgfile" || echo '{}'; } \
          | $jq --arg n "$name" --arg c "$want" '.mcpServers[$n] = { command: $c }'); then
          echo "archidekt-mcp: could not update $cfgfile" >&2
        elif [[ -v DRY_RUN ]]; then
          echo "archidekt-mcp: would register $want in $cfgfile"
        else
          mkdir -p "$(dirname "$cfgfile")"
          tmp=$(mktemp "$cfgfile.XXXXXX")
          printf '%s\n' "$new" >"$tmp" && mv "$tmp" "$cfgfile"
          echo "archidekt-mcp: registered in Claude Desktop; restart the app to load it"
        fi
      fi
    '';
  };
}
