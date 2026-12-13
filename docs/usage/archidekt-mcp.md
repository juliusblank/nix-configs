# Archidekt MCP Server (serenity)

Claude Desktop on serenity can search Magic cards and keep decks on
[Archidekt](https://archidekt.com) through the community server
[`command-tower-mcp`](https://github.com/domainellipticlanguage/command-tower-mcp)
(roadmap #74 in `docs/SPEC.md`). Module: `home/modules/archidekt-mcp.nix`
(`custom.archidektMcp.enable`).

- **Tools:** `create_deck`, `list_decks`, `read_deck`, `diff_decks`,
  `update_deck`, `create_custom_card`, `edit_custom_card`,
  `list_custom_cards`, `delete_custom_card` (Archidekt; need the login),
  `lookup_cards`, `search_cards` (Scryfall; no login).
- **No prices:** the server returns no card prices (no EUR, no USD); its
  instructions point Claude to MTGGoldfish for prices.
- **Login:** the wrapper `archidekt-mcp` reads the Archidekt username and
  password from 1Password each time Claude Desktop starts the server. Nothing
  is written to a config file.
- **Claude Desktop only.** Claude Code does not get the server.

## One-time setup

1. In 1Password, create the item **`Archidekt`** in the **Private** vault with
   the fields `username` and `password`. Use a password that you use only for
   Archidekt: the server is an unvalidated fan project.
2. Deploy (`just deploy serenity`). The deploy installs Claude Desktop (cask
   `claude`) and adds the server to
   `~/Library/Application Support/Claude/claude_desktop_config.json` as
   `mcpServers.command-tower`. Other keys in that file stay as they are; the
   deploy writes it only when the entry differs.
3. Quit and restart Claude Desktop. Settings → Developer lists
   `command-tower`. On the first start, 1Password asks to allow access for
   `op`.
4. Test: ask Claude Desktop to list your Archidekt decks (`list_decks`).

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Server fails at start; log says `cannot read op://Private/Archidekt/…` | 1Password is locked, or the item or a field is missing. Unlock 1Password, check the item, restart Claude Desktop. |
| `Login failed: 400` | Wrong username or password in the 1Password item. |
| Server missing in Claude Desktop | Restart the app after the deploy. Check `mcpServers.command-tower` in the config file; the next deploy adds it back if it is missing. |

Logs: `~/Library/Logs/Claude/mcp-server-command-tower.log`.

## Updates

The server is pinned to a reviewed commit (`rev` in the module), because it
receives the Archidekt password. Before moving the pin:

1. Read the diff since the pinned commit: what is sent where
   (`utils/archidekt.js`, `utils/scryfall.js`), new dependencies, install
   scripts, child processes.
2. Update `rev`, `hash` and `npmDepsHash` (build once with `lib.fakeHash`
   to get each hash) and the review date in the module comment.

The build runs npm with `--ignore-scripts`: `package.json` lists `puppeteer`
(which downloads Chrome at install time) and a puppeteer stealth plugin, but
no code uses them.
