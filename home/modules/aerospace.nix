{ config, ... }:

{
  # AeroSpace tiling WM config — installed as Homebrew cask in each host's
  # configuration.nix; this module manages ~/.aerospace.toml and the login agent.
  #
  # Layout: 7 workspaces (1=term+code, 2=web (accordion), 3=comms, 4=docs+tickets, 5=music, 6=flex,
  # 7=on-call radar).
  # Mod key: alt. Default layout: tiles (alt-/ tiles, alt-, accordion).
  # Cycling: macOS native (cmd+tab, cmd+`).
  #
  # Monitor pinning when docked (workspace-to-monitor-force-assignment):
  #   one external:   workspaces 1, 2, 4, 7 on it; 3, 5, 6 on the laptop
  #   two externals (left external · laptop · right external):
  #     left: 1 (code) · laptop: 3, 5, 6 · right: 2, 4, 7
  # When undocked, all workspaces collapse to the laptop screen.
  home.file."${config.home.homeDirectory}/.aerospace.toml".text = ''
    after-login-command = []
    after-startup-command = []

    # Autostart is the launchd agent below; AeroSpace's own login item only gets
    # registered while the app runs, so it was lost whenever AeroSpace was not running.
    start-at-login = false

    # Layout
    default-root-container-layout = 'tiles'
    default-root-container-orientation = 'auto'

    # Hidden windows of an accordion do not peek out at the edges (default: 30 px).
    accordion-padding = 0

    # The mouse follows focus to the other monitor (for example after alt-3), so
    # scrolling reaches the focused window.
    on-focused-monitor-changed = ['move-mouse monitor-lazy-center']

    # Pin workspaces to monitors when both are connected. AeroSpace tests each
    # entry in the array in order; the first match wins. If none match (e.g.
    # undocked), the workspace falls back to the active monitor.
    #
    # External monitors host workspaces 1/2/4/7 (primary work surface):
    #   - DELL U2724DE: office
    #   - DELL P2419HC: travel/secondary dock; a pair of them at the dock with
    #     three screens. AeroSpace names two monitors of the same model
    #     `DELL P2419HC (1)` / `(2)`, left to right: the left one gets code,
    #     the right one web, docs and the on-call radar. The patterns are
    #     regexes, so the parentheses are escaped.
    #   - PHL 42M2N8900: home 42" 4K
    # Laptop hosts workspaces 3/5/6 (comms, music, flex).
    [workspace-to-monitor-force-assignment]
    1 = ['DELL U2724DE', 'PHL 42M2N8900', 'DELL P2419HC \(1\)', 'DELL P2419HC', 'main']
    2 = ['DELL U2724DE', 'PHL 42M2N8900', 'DELL P2419HC \(2\)', 'DELL P2419HC', 'main']
    4 = ['DELL U2724DE', 'PHL 42M2N8900', 'DELL P2419HC \(2\)', 'DELL P2419HC', 'main']
    7 = ['DELL U2724DE', 'PHL 42M2N8900', 'DELL P2419HC \(2\)', 'DELL P2419HC', 'main']
    3 = ['Built-in Retina Display', 'secondary']
    5 = ['Built-in Retina Display', 'secondary']
    6 = ['Built-in Retina Display', 'secondary']

    # --- Auto-assign apps to workspaces ---

    # Workspace 1: term + code
    [[on-window-detected]]
    if.app-id = 'com.mitchellh.ghostty'
    run = ['move-node-to-workspace 1']

    [[on-window-detected]]
    if.app-id = 'com.microsoft.VSCode'
    run = ['move-node-to-workspace 1']

    # Workspace 2: web. Accordion: the focused browser fills the screen, the others
    # hide behind it (alt-h / alt-l switch). AeroSpace has no per-workspace default
    # layout, so each rule sets it on the workspace container of the new window.
    [[on-window-detected]]
    if.app-id = 'org.nixos.firefox'  # home-manager programs.firefox build
    run = ['move-node-to-workspace 2', 'layout h_accordion']

    [[on-window-detected]]
    if.app-id = 'org.mozilla.firefox'  # Mozilla build, e.g. installed via Iru Self Service
    run = ['move-node-to-workspace 2', 'layout h_accordion']

    [[on-window-detected]]
    if.app-id = 'company.thebrowser.dia'  # Dia (replaced Arc)
    run = ['move-node-to-workspace 2', 'layout h_accordion']

    # Workspace 3: comms
    [[on-window-detected]]
    if.app-id = 'com.tinyspeck.slackmacgap'
    run = ['move-node-to-workspace 3']

    [[on-window-detected]]
    if.app-id = 'com.apple.mail'
    run = ['move-node-to-workspace 3']

    [[on-window-detected]]
    if.app-id = 'ru.keepcoder.Telegram'
    run = ['move-node-to-workspace 3']

    # Workspace 4: docs + tickets
    [[on-window-detected]]
    if.app-id = 'notion.id'
    run = ['move-node-to-workspace 4']

    [[on-window-detected]]
    if.app-id = 'com.linear'
    run = ['move-node-to-workspace 4']

    [[on-window-detected]]
    if.app-id = 'md.obsidian'
    run = ['move-node-to-workspace 4']

    # Workspace 5: music
    [[on-window-detected]]
    if.app-id = 'com.spotify.client'
    run = ['move-node-to-workspace 5']

    # Float utility apps that don't tile well
    [[on-window-detected]]
    if.app-id = 'com.apple.systempreferences'
    run = ['layout floating']

    [[on-window-detected]]
    if.app-id = 'com.apple.SystemPreferences'
    run = ['layout floating']

    [[on-window-detected]]
    if.app-id = 'com.1password.1password'
    run = ['layout floating']

    [[on-window-detected]]
    if.app-id = 'com.apple.finder'
    run = ['layout floating']

    # Short-lived apps float, so a ghost window (AeroSpace misses the close event,
    # nikitabobko/AeroSpace#1615, watched in #148) takes no tile. Script Editor opens for
    # `osascript display notification` permission prompts.
    [[on-window-detected]]
    if.app-id = 'com.apple.TextEdit'
    run = ['layout floating']

    [[on-window-detected]]
    if.app-id = 'com.apple.ScriptEditor2'
    run = ['layout floating']

    [[on-window-detected]]
    if.app-id = 'com.apple.Preview'
    run = ['layout floating']

    [[on-window-detected]]
    if.app-id = 'com.apple.ActivityMonitor'
    run = ['layout floating']

    # --- Keybindings (mod = alt) ---
    [mode.main.binding]

    # Focus
    alt-h = 'focus left'
    alt-j = 'focus down'
    alt-k = 'focus up'
    alt-l = 'focus right'

    # Move window
    alt-shift-h = 'move left'
    alt-shift-j = 'move down'
    alt-shift-k = 'move up'
    alt-shift-l = 'move right'

    # Switch workspace
    alt-1 = 'workspace 1'
    alt-2 = 'workspace 2'
    alt-3 = 'workspace 3'
    alt-4 = 'workspace 4'
    alt-5 = 'workspace 5'
    alt-6 = 'workspace 6'
    alt-7 = 'workspace 7'

    # Move focused window to workspace
    alt-shift-1 = 'move-node-to-workspace 1'
    alt-shift-2 = 'move-node-to-workspace 2'
    alt-shift-3 = 'move-node-to-workspace 3'
    alt-shift-4 = 'move-node-to-workspace 4'
    alt-shift-5 = 'move-node-to-workspace 5'
    alt-shift-6 = 'move-node-to-workspace 6'
    alt-shift-7 = 'move-node-to-workspace 7'

    # Workspace cycling (back-and-forth)
    alt-tab = 'workspace-back-and-forth'

    # Resize
    alt-minus = 'resize smart -50'
    alt-equal = 'resize smart +50'

    # Layout of the focused window's container (AeroSpace defaults). Press again
    # to swap horizontal / vertical.
    alt-slash = 'layout tiles horizontal vertical'
    alt-comma = 'layout accordion horizontal vertical'

    # Toggle floating / tiling for focused window
    alt-f = 'layout floating tiling'

    # Toggle fullscreen for focused window (fills the workspace)
    alt-shift-f = 'fullscreen'

    # Reload config
    alt-r = 'reload-config'

    # Monitors: move the focused workspace / window to the next monitor
    alt-shift-tab = 'move-workspace-to-monitor --wrap-around next'
    alt-shift-period = 'move-node-to-monitor --wrap-around next'

    # Service mode (AeroSpace defaults): one command, then back to main
    alt-shift-semicolon = 'mode service'

    [mode.service.binding]
    esc = ['reload-config', 'mode main']
    r = ['flatten-workspace-tree', 'mode main']  # reset a messy layout
    f = ['layout floating tiling', 'mode main']
    backspace = ['close-all-windows-but-current', 'mode main']

    # Group the focused window with its neighbour in one container
    alt-shift-h = ['join-with left', 'mode main']
    alt-shift-j = ['join-with down', 'mode main']
    alt-shift-k = ['join-with up', 'mode main']
    alt-shift-l = ['join-with right', 'mode main']
  '';

  # Start AeroSpace at every login (and on activation). `open -a` goes through
  # LaunchServices and is a no-op when AeroSpace already runs. No KeepAlive: quitting
  # AeroSpace on purpose keeps it quit until the next login.
  launchd.agents.aerospace = {
    enable = true;
    config = {
      Label = "com.juliusblank.aerospace";
      ProgramArguments = [
        "/usr/bin/open"
        "-a"
        "AeroSpace"
      ];
      RunAtLoad = true;
    };
  };
}
