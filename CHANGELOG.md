# Changelog

Generated from conventional commit messages via [git-cliff](https://github.com/orhun/git-cliff).
## v2026.12.3 — 2026-12-18

### Bug Fixes
- **ci:** run the PR labeler on pull_request (#359)
- **concinnity:** one MFA session cache item, aws-mcp fails visibly (#87) (#358)
- **home:** zse Slack requests work with the new Slack search tool (#364)
- **ci:** ci-passed passes only on success or skipped (#367)
- **home:** zse-sh Slack search finds user-group pings and the whole week (#368)

### CI/CD
- build on macOS only on main, input updates and with ci:build (#88) (#362)

### Documentation
- **spec:** roadmap row 88, macOS CI builds only on main, input updates and on demand (#360)
- **spec:** roadmap row 89, zse ticket session moves to the ticket's repo (#361)

### Features
- **home:** zse code sessions start in their own worktree (#90) (#366)
## v2026.12.2 — 2026-12-18

### Bug Fixes
- **concinnity:** update only used marketplaces, in parallel (#336)
- **home:** zse picker shows oncall sessions in the shifts group (#338)
- **home:** zse-agent sets a UTF-8 locale (#345)
- **home:** zse sessions view shows no dry-run badge for the idle rule (#79) (#346)
- **home:** zse picker keys work again after a reload (#348)
- **home:** zse ticket sessions start in the ticket's repo (#85) (#355)

### CI/CD
- bump cachix/install-nix-action (#245)

### Chores
- **changelog:** update CHANGELOG.md for v2026.12.1 (#328)
- stop tracking the Claude Code scheduler lock (#343)

### Documentation
- **spec:** incident tab in the zse shift layout (#55) (#324)
- **spec:** plan zse usage stats (#78) and automatic hibernation (#79) (#327)
- **spec:** plan the zse on-call layout with a radar tab (#80) (#334)
- **spec:** roadmap row 77, rex instead of Zellij (idea) (#323)
- **spec:** roadmap row 82, /explore as a user skill (#350)
- **spec:** roadmap row 83, friction collector and weekly triage (#352)

### Features
- **home:** zse shift layout with roles, release pane and cover requests (#55) (#269)
- **darwin:** AltTab window switcher on both hosts (#329)
- **home:** AWS account groups, role underline and careful mark in the status line (#75) (#330)
- **home:** zse shift incident tab (#55, step 2) (#331)
- **darwin:** AltTab on Cmd-Tab, Alt-Tab stays with AeroSpace (#335)
- **home:** zse on-call radar tab (#80, step 1) (#337)
- **home:** AeroSpace layout for three screens and workspace 7 (#339)
- **home:** alerter package and zse-notify (#79) (#340)
- **home:** zse agent tick and resource stats (#78, part 1) (#342)
- **home:** zse automatic hibernation (#79) (#344)
- **darwin:** start AltTab at login with a launchd agent (#349)
- **home:** zse shift handover tab (#55, step 4) (#333)
- **home:** zse shift support tab (#55, step 3) (#332)
- **home:** /explore as a user skill with a local store (#82) (#351)
- **home:** zse-friction collector and weekly /friction triage (#83) (#353)
- **home:** zse picker preview with labels, aligned fields, readable times (#84) (#354)
- **home:** zse agent checks my open PRs for merge conflicts (#86) (#356)
## v2026.12.1 — 2026-12-15

### Bug Fixes
- **home:** zse pick column alignment and a visible current row (#56) (#270)
- **home:** zse names a Claudius PR's requester from its footer (#275)
- **home:** zse marks a Claude that hangs after exit as exited, not waiting (#304)
- **concinnity:** sandbox write grant for ~/.local/state/review-plus (#308)
- **justfile:** gc collects the store as root, outside zellij (#309)
- **concinnity:** AWS MCP proxy without --read-only, so run_script is available (#314)
- **flake:** upgrade nix-homebrew and remove the cask pins (#205)
- **flake:** update nix-homebrew to Homebrew 7.0.15 (#316)
- **flake:** update homebrew-cask for Telegram 13.5.0 (#322)
- **home:** status line reads the session's AWS profiles from the registry (#317)

### CI/CD
- build on the macos-26 runner image (#325)

### Chores
- **changelog:** update CHANGELOG.md for v2026.11.9 (#263)
- **flake:** add shellcheck to the devShell and to just check (#268)
- **deps:** update flake inputs for serenity and concinnity; drop the vscode overlay (#204)

### Documentation
- **spec:** zse shift layout for Release Manager and Support Hero (#55) (#265)
- **spec:** zse sessions view columns, short status and attention shading (#56) (#266)
- **spec:** AWS MCP with read-only profiles from the context, AWS links in Firefox (#59) (#276)
- **spec:** AWS credentials only in shell panes; assume switches in place (#63) (#291)
- **spec:** zse recommends AWS read profiles for a new session (#65); no automatic assume (#63) (#293)
- **spec:** roadmap newest first with a status column; link the spec from the README (#296)
- **spec:** consistency fixes from the SPEC review (#297)
- remove internal data from the public repo (#315)
- **spec:** sync the SPEC and roadmap with the code (#318)
- **spec:** plan two CI roles, one for main and one for PRs (#76) (#321)
- sync README, usage docs and agent rules with the code (#319)

### Features
- **home:** zse sessions view layout with action icons and activity icons (#54) (#264)
- **home:** zse sessions view columns, short status and attention shading (#56) (#267)
- **home:** AeroSpace puts Dia on workspace 2 in accordion (replaces Arc) (#271)
- **home:** zse-ci counts a local review-plus review as a review (#272)
- **home:** zse requests view like the sessions view, NEW column, review wait (#58) (#274)
- **home:** zse CLI colours, spinner, restart panel and a start timeout (#57) (#273)
- **home:** zse request errors with a reason, and a zse log (#60) (#280)
- **home:** zse review by pasted PR URL, weekly check of the picker rules (#61) (#281)
- **home:** zse STATUS says what is new; bot comments are not news (#277)
- **concinnity:** AWS MCP through mcp-proxy-for-aws with read profiles only (#59) (#278)
- **concinnity:** Claude Code sandbox strict mode and grants (#282)
- **concinnity:** drawio-export wrapper, excluded from the Claude Code sandbox (#284)
- **concinnity:** headless Chrome and node 22 for Claude Code diagrams (#285)
- **home:** Ghostty background opacity 0.85 (was 0.9) (#283)
- **home:** zse AWS profile lists for the AWS MCP (#59) (#287)
- **concinnity:** Finicky routes AWS links to Firefox containers (#59) (#288)
- **concinnity:** register the AWS MCP server at activation; credential item from a local file (#59) (#290)
- **concinnity:** start the AWS MCP proxy only in sessions with AWS profiles (#64) (#292)
- **concinnity:** AWS credentials only in shell panes; assume switches in place (#63) (#294)
- **home:** zse proposes AWS read profiles for a new session (#65) (#295)
- **serenity:** split the dj backup group into dj (Library + DJ apps) and music (all of ~/Music) (#302)
- **justfile:** backup-restore recipe; SPEC restore steps use it (#299)
- **home:** zse picker opens at 80% x 80%, centred (#305)
- **home:** zse weekly review-improver check (#68) (#306)
- **home:** zse work values in an untracked work file (#69) (#303)
- **home:** zse ls as a panel like zse restart (#72) (#307)
- **home:** zse --join starts a project session that joins a running project (#71) (#300)
- **home:** zse requests: squad window, bot PRs for you, clearer report (#310)
- **serenity:** Claude Desktop with the Archidekt MCP server (roadmap #74) (#312)
- **concinnity:** Claude Code status line with the session's AWS profile (#75) (#313)
- **home:** status line shows the AWS profile as a coloured risk badge (#75) (#326)

### Refactoring
- **home:** zse project layout tab 'project' (was 'master') (#301)
## v2026.11.9 — 2026-11-30

### Bug Fixes
- **concinnity:** run `open` outside the Claude Code sandbox (#243)
- **home:** zse reads the current SH shift from current_shifts (#50) (#253)
- **home:** zse checks each SH message against the shifts before the merge (#50) (#254)

### Chores
- **changelog:** update CHANGELOG.md for v2026.11.8 (#240)

### Documentation
- **spec:** stacks and ticket groups in zse pick (#47) (#242)
- **spec:** stale sessions and kill from the zse picker (#49) (#247)
- **spec:** SH requests as a source of their own in the zse requests view (#251)
- **spec:** colors in the zse requests view (#255)
- **spec:** status icons, SH and stopped sessions in the zse sessions view (#258)
- **spec:** fast zse pickers and Claudius PRs of my team (#260)
- **spec:** zse sessions view layout with action icons and clear wording (#262)

### Features
- **home:** zse pick keeps stacked PRs and ticket groups together (#47) (#244)
- **home:** zse makes the review worktree before claude starts (#241)
- **home:** zse kill keeps unsafe worktrees, removes the conversation, Ctrl-X in the picker (#49) (#248)
- **home:** zse pick marks stale sessions (#49) (#249)
- **home:** zse -r resumes an existing Claude conversation (#250)
- **home:** zse shows SH requests with a siren, first in the requests view (#50) (#252)
- **home:** colors in the zse requests view (#51) (#256)
- **home:** zse picker underlines the current row in its tier color (#257)
- **home:** zse sessions view shows status icons, SH sessions and stopped sessions (#52) (#259)
- **home:** fast zse pickers and Claudius PRs of my team (#53) (#261)
## v2026.11.8 — 2026-11-27

### Bug Fixes
- **concinnity:** claude-plugin-sync finds git during activation (#216)
- **concinnity:** disable tktl-eng-frontend; SPEC prek sandbox (#33), node hooks (#43) (#217)
- **home:** zse tab names in background sessions; detached HEAD in the shell pane (#220)
- **home:** review session start — worktree wait, synced plugin, sandbox (#225)
- **home:** zse pick aligns the name and review columns (#42) (#229)
- **home:** zse pick switches to review requests with Tab (#47) (#233)
- **home:** zse requests keep every Slack PR link; CI pane drops replaced runs (#47) (#235)

### Chores
- **changelog:** update CHANGELOG.md for v2026.11.7 (#203)

### Documentation
- **spec:** #42 phase 3 also colours Claude's prompt bar (/color, from #207) (#219)
- **spec:** review status pane without asking Claude (#44) (#218)
- **spec:** zse system resources per session (#45) (#222)
- **spec:** review requests in the zse picker (#47) (#230)

### Features
- **home:** zse panes export DELIVERY_SESSION for the delivery plugins (#208)
- **home:** set git delivery.branchPrefix for the delivery plugins (#209)
- **concinnity:** switch to the tktl-eng-delivery plugin (#212)
- **concinnity:** run git fetch, pull and push outside the Claude Code sandbox (#213)
- **home:** AeroSpace bindings for tiles and accordion layout (#210)
- **concinnity:** install and update Claude Code plugins on deploy (#214)
- **home:** zse session names, activity, picker and colours (#215)
- **home:** zse activity, picker and stop guard (#42 phase 2) (#223)
- **home:** review status pane — PR status without asking Claude (#44) (#221)
- **home:** zse colours per session type and shade (#42 phase 3) (#224)
- **home:** zse pick groups by type, cycles, tints rows (#42) (#226)
- **home:** review states in zse-ci, the picker and zse ls (#42, #44) (#227)
- **home:** zse tints the Ghostty background per session (#42) (#228)
- **home:** zse pick shows the PR author after a review's name (#42) (#231)
- **home:** review requests view in zse pick — GitHub and Slack (#47) (#232)
- **home:** zse pick columns, request sources and order (#47) (#234)
- **home:** zse finds Slack and Linear review requests without model choices (#47) (#237)
- **home:** review sessions start /review-plus:review (#48) (#239)
- **home:** zse review requests sort by a source score (#47) (#238)
## v2026.11.7 — 2026-11-20

### Bug Fixes
- **serenity:** install Mixed In Key from a local cask tap (#189)
- **home:** add a fallback font for circled digits in Ghostty (#192)

### Documentation
- **spec:** add roadmap #40 for the deslop writing skill (#184)
- **explore:** add rekordbox-tagging and track-prep (#194)
- **explore:** rekordbox-tagging points to the spannungsbogen repo (#197)
- **serenity:** Mixed In Key settings don't stop analysis writes (#191)
- **explore:** sync music explorations with the serenity cleanup (#199)
- **explore:** music target structure and rekordbox findings (I1) (#174)
- **spec:** Team ID check for security-relevant casks (#202)

### Features
- **serenity:** install Microsoft Outlook via Homebrew cask (#187)
- **serenity:** install Mixed In Key via Homebrew cask (#188)
- **serenity:** keep Mixed In Key from writing to music files (#190)
- **infra:** let the local tofu user use the infra repo's state (#195)
- **infra:** make Copilot code review on demand only (#196)
- **serenity:** install Google Chrome with the Claude in Chrome extension (#193)
- **home:** accordion layout on AeroSpace workspace 2 (#155)
- **serenity:** install AusweisApp via Homebrew cask (#200)
## v2026.11.6 — 2026-11-11

### Bug Fixes
- **home:** readable selection in Zellij lists (0x96f theme) (#176)
- **home:** refuse a review session that belongs to another checkout (#180)

### Chores
- **changelog:** update CHANGELOG.md for v2026.11.5 (#173)
- **infra:** drop the one-time ruleset import blocks (#179)

### Documentation
- **spec:** roadmap #39 — design doc review with /review:doc (#175)
- **spec:** mark roadmap #39 as implemented, pending deploy (#181)
- **spec:** mark roadmap #34 and #39 as done (#182)

### Features
- **infra:** manage Copilot review and main rulesets; add Copilot instructions (#178)
- **home:** zse review-doc use case for design doc reviews (#177)
## v2026.11.5 — 2026-11-09

### CI/CD
- **release:** publish a GitHub release with the tag's notes (#170)

### Chores
- **changelog:** update CHANGELOG.md for v2026.11.4 (#169)

### Features
- **serenity:** install macOS updates by hand only (#171)
- **darwin:** start AeroSpace at login with a launchd agent (#172)
## v2026.11.4 — 2026-11-09

### Chores
- **changelog:** update CHANGELOG.md for v2026.11.3 (#164)
- **deps:** update flake inputs; work around vscode 1.144 ripgrep path (#168)

### Documentation
- **explore:** add music-collection-quality exploration (#166)

### Features
- **serenity:** back up in groups (dj with all of ~/Music, documents) (#165)
## v2026.11.3 — 2026-11-07

### Bug Fixes
- **infra:** give CI s3:ListBucket on the backup bucket (#162)
- **darwin:** register only the current Firefox with LaunchServices (#153)

### Chores
- **changelog:** update CHANGELOG.md for v2026.11.2 (#159)

### Documentation
- **spec:** add roadmap #37 — AWS IAM Identity Center as code (#160)
- **spec:** plan the rekordbox restore test (#163)

### Features
- **infra:** backup S3 bucket and IAM permissions (#161)
- **serenity:** restic S3 backup (manual for now) (#126)
## v2026.11.2 — 2026-11-07

### Bug Fixes
- **serenity:** pass --cleanup to brew bundle instead of --force-cleanup (#157)

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.13 (#152)

### Features
- **devshell:** manual gc via just with a 30-day reminder (#154)
- **serenity:** Harmonic DJ evaluation — app derivation, spec and research (#124)
## v2026.10.13 — 2026-10-26

### Bug Fixes
- **home:** move Zellij sockets to ~/.cache/zj for longer session names (#136)
- **home:** zse drops Claude Code session markers before starting Zellij (#139)
- **home:** match home-manager Firefox bundle ID in AeroSpace (#141)
- **ci:** upstream watch falls back to date check on API errors (#151)
- **darwin:** work around lost LaunchServices pid for wrapped Firefox (#142)

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.12 (#132)
- **deps:** upgrade to nixpkgs, nix-darwin and home-manager 26.05 (#134)

### Documentation
- **spec:** roadmap #33 — fix git push, gh and prek in the Claude Code sandbox (#135)

### Features
- **concinnity:** declare jbl-personal marketplace and plugins in Nix (#133)
- **home:** Explorations — /explore skill, docs/explorations and zse explore use case (#137)
- **home:** add zse stop --all; mark nixpkgs 26.05 done in SPEC (#138)
- **concinnity:** enable deploy-on-aws plugin and add uv (#140)
- **home:** float short-lived apps in AeroSpace (#144)
- **ci:** upstream watch with daily reminders (#145)
- **concinnity:** notify when ykman waits for a YubiKey touch (#143)
## v2026.10.12 — 2026-10-17

### Bug Fixes
- **devshell:** install pre-commit hook in linked worktrees (#127)

### CI/CD
- move macOS jobs from the retiring macos-14 image to macos-15 (#128)
- build each host once, cancel superseded PR runs, add Dependabot (#129)
- bump the github-actions group with 7 updates (#130)
- **labels:** expand PR labels: devshell, type:* by branch, status:* (#131)

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.11 (#122)

### Features
- **home:** zse project layout shows agent status; agents tab scoped to repo (#123)
- **home:** zse restart stops and restores sessions to pick up a new layout (#125)
## v2026.10.11 — 2026-10-16

### Bug Fixes
- **home:** zse keeps session names in devshell repos; panes load their devshell via zse-env (#121)

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.10 (#120)
## v2026.10.10 — 2026-10-16

### Features
- **home:** CI pane for review, worktree-aware git pane, tig refresh (#118)
- **home:** zse session registry and zse <verb> CLI; no Zellij resurrection (#119)
## v2026.10.9 — 2026-10-16

### Bug Fixes
- **home:** zsek deletes the session by default; zsek -k keeps it (#116)
## v2026.10.8 — 2026-10-15

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.7 (#113)

### Features
- **home:** show tabs in zse layouts via zellij compact-bar (#114)
## v2026.10.7 — 2026-10-14

### Bug Fixes
- **home:** give each zse session its own Claude conversation (#112)

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.6 (#111)
## v2026.10.6 — 2026-10-14

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.5 (#108)

### Documentation
- sync spec and docs with code (#109)

### Features
- **home:** export ZSE_USE_CASE in every zse claude pane (#110)
- **home:** zsh completion for `just deploy` hosts and refs (#107)
## v2026.10.5 — 2026-10-14

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.4 (#105)

### Features
- **justfile:** deploy a release or any ref; fold `deployed` into `status` (#106)
## v2026.10.4 — 2026-10-14

### Bug Fixes
- **home:** review layout — use explicit `/review:review` + doc sweep (#91)
- **concinnity:** sign ~/github/jbl-taktile/ commits with the work key (#94)

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.3 (#90)
- **infra:** watch shell.nix in .envrc so hook body changes land immediately (#92)

### Documentation
- **spec:** add row 28 — Nix-ify jbl-personal marketplace once stable (#95)
- remote SSH auth + signing options; SPEC row 29 TODO (#100)
- **spec:** add TODO to fix the Zellij git pane (#102)

### Features
- **home:** zr -l review accepts a GitHub PR URL (#93)
- **home:** rename `zr`/`zrp`/`zrk` → `zse`/`zsep`/`zsek` (#96)
- **concinnity:** allow `aws` outside the Claude Code sandbox (#97)
- **home:** one-stroke Zellij session switcher — `Ctrl Space` + `zss` (#98)
- **home:** `zse -l ticket` creates worktree on `<USER>/<ticket>` branch (#99)
- **home:** enable Claude Code Remote Control in every zse layout (#101)
- **justfile:** record deploys as GitHub Deployments per host (#104)
- **home:** add `daily` Zellij layout with a task-list pane (#103)
## v2026.10.3 — 2026-10-13

### Bug Fixes
- **home:** zr/zrp — attach to exited sessions to trigger resurrection (#84)
- **home:** zrk — rename `status` local to avoid zsh read-only collision (#89)

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.2 (#82)

### Features
- **home:** add use-case Zellij layouts (code, project, ticket, review) (#85)
- **home:** zr/zrp/zrk CLI with use-case + AWS binding (#86)
- **home:** one-time welcome banner in ticket/project/review shell panes (#87)
- **concinnity:** allow `gh` outside the Claude Code sandbox (#88)

### Refactoring
- **home:** extract Zellij config into its own module; swap pane to tig (#83)
## v2026.10.2 — 2026-10-12

### Bug Fixes
- **home:** zr — use `-n` to create a Zellij session with a layout (#79)
- **home:** add status bar back to Zellij `repo` layout (#80)

### Chores
- **changelog:** update CHANGELOG.md for v2026.10.1 (#77)

### Features
- **home:** add Zellij with per-repo layout (#78)
- **home:** add `zrp` for Zellij sessions with Claude's resume picker (#81)
## v2026.10.1 — 2026-10-12

### Bug Fixes
- **flake:** pin homebrew-cask and homebrew-aerospace to pre-postflight_steps commits (#62)
- **home:** remove stray ~/.gitconfig shadow, port needed settings to nix (#58)
- **concinnity:** use exact Firefox bundle path in `login` helper (#56)
- **home:** split git signing key per host (#72)
- **concinnity:** sign personal commits with a dedicated signing key (#74)

### Chores
- **changelog:** update CHANGELOG.md for v2026.09.2 (#60)
- **devshell:** drop per-commit CHANGELOG regeneration (#76)

### Documentation
- add roadmap items #23-24 and sync quick-reference commands (#61)
- reflect per-host signing key split (#73)
- **spec:** add roadmap row #26 — Claude Code session terminal management (#75)
- **spec:** document S3 cache retention / lifecycle policy (#70)

### Features
- **concinnity:** manage claude-code CLI via nix (#64)
- **ci:** auto-label PRs by scope via actions/labeler (#71)
- **aerospace:** include DELL P2419HC as primary external monitor (#67)
- **concinnity:** declare taktile-skills marketplace and plugins for claude-code (#66)
- **home:** add `todo` shell helper for daily-tasks capture (#59)

### Performance
- **ci:** parallelize host builds and cache concinnity closure (#65)
- **serenity:** move telegram from nix to homebrew cask (#68)
- **ci:** run push-cache on same-repo PRs too (#69)
## v2026.09.2 — 2026-09-29

### Bug Fixes
- **flake:** pin homebrew-cask to pre-depends_on-regression commit (#49)
- **lint:** consolidate repeated attribute keys to resolve statix W20 warnings (#52)
- **flake:** unpin nix-homebrew and homebrew-cask (#53)

### Chores
- **changelog:** update CHANGELOG.md for v2026.05.1 (#46)
- **deps:** update flake inputs (#50)

### Features
- **home:** add statix Nix linter to devShell and pre-commit hook (#51)
- **home:** set neovim as default editor and add ... alias (#47)
- **serenity:** add 1Password Firefox extension (#54)
- **home:** install github/gh-stack CLI extension for stacked PRs (#55)
- **justfile:** add deploy status tracking and just status recipe (#57)
- **darwin:** add AeroSpace tiling WM with 6-workspace layout (#48)
## v2026.05.1 — 2026-05-04

### Bug Fixes
- **home:** kill gpg-agent before GitHub key import to release keyboxd lock (#42)

### Chores
- **changelog:** update CHANGELOG.md for v2026.04.8 (#35)
- **deps:** update flake inputs (#45)

### Features
- concinnity host, GitHub layout, and work/personal isolation (#36)
- **darwin:** declare hostnames via networking.hostName (#39)
- **concinnity:** AWS auth overhaul — aws-vault, granted, Firefox containers, zsh perf (#41)
- **home:** add treesitter and vim aliases to neovim (#43)
- **home:** shell aliases, git aliases, and zsh tweaks from digga (#44)
## v2026.04.8 — 2026-04-24

### Bug Fixes
- **home:** quote IdentityAgent path to handle space in "Group Containers" (#32)

### Chores
- **changelog:** update CHANGELOG.md for v2026.04.7 (#30)
- **deps:** upgrade nixpkgs, nix-darwin, home-manager to 25.11 (#31)

### Features
- **home:** declarative AWS CLI config via home/modules/aws.nix (#33)
## v2026.04.7 — 2026-04-20

### Bug Fixes
- **darwin:** use ~ instead of $HOME in SSH IdentityAgent path (#28)
- **home:** add gnupg to verify GitHub GPG-signed commits (#29)

### Chores
- **changelog:** update CHANGELOG.md for v2026.04.6 (#26)

### Features
- **home:** configure SSH commit signing via 1Password (#27)
## v2026.04.6 — 2026-04-20

### Bug Fixes
- **changelog:** keep v-prefix in section headers to match tag names (#25)
## v2026.04.5 — 2026-04-20

### Bug Fixes
- **release:** use GitHub PAT to open release PR so CI triggers (#23)
## v2026.04.4 — 2026-04-20

### Refactoring
- **ci:** path-aware jobs with fan-in aggregator (#21)
## v2026.04.3 — 2026-04-20

### Bug Fixes
- **release:** hoist GH_TOKEN to job level so gh cli can open PR (#18)
## v2026.04.1 — 2026-04-20

### Bug Fixes
- **serenity:** move 1password-cli from brews to casks
- **infra:** correct IAM role name to nix-configs-github-actions
- **infra:** add empty filter to lifecycle rule to satisfy provider requirement
- **infra:** update CI build step from macbook-private to serenity (#1)
- **infra:** harden CI workflow — real darwin build on every PR (#12)
- **changelog:** pre-commit hook + release PR instead of direct push (#17)

### Documentation
- add CLAUDE.md and update spec with planned changes
- **spec:** fix stale AWS isolation section and mark cache/CI as planned
- **spec:** add planned AWS IAM Identity Center migration
- **spec:** note CI workflow exists, update item 3 notes
- **spec:** expand CI item notes, add nixpkgs 26.05 upgrade task
- **spec:** add tf-apply guardrails and plan-to-file workflow items (#4)
- **spec:** add Code Conventions section and scoped CLAUDE.md files (#5)
- **spec:** audit roadmap status and prep nixpkgs 26.05 notes (#11)

### Features
- replace agenix with 1Password for secrets and SSH management
- **home:** manage ~/.ssh/config via home-manager
- **infra:** add tf-import recipe to justfile
- **flake:** add nixfmt-rfc-style pre-commit hook via devShell
- **infra:** enforce branch+PR workflow, squash-only merges (#2)
- **flake:** add tofu fmt and flake.lock pre-commit hooks (#3)
- **infra:** add tf-apply guardrails (#7)
- **infra:** tf-apply guardrails and plan-to-file workflow (#8)
- **infra:** wire up nix binary cache (#10)
- **infra:** bring state backend under tofu management (#13)
- **changelog:** add git-cliff changelog generation (#15)

### Refactoring
- **infra:** rename github_repository resource to nix_configs
- **devshell:** inject AWS credentials once in shellHook (#14)

