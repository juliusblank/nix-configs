# zse work settings: an example. Copy it to ~/.config/zse/work.zsh (not
# tracked; ZSE_WORK_CONFIG changes the path) and put in your own values.
# zse sources the file after its defaults, so every line here wins; the
# review status pane (zse-ci) reads the four scalars at the top.
# See "Work settings" in zse.zsh and docs/usage/zellij.md.

# Drop this prefix / suffix from repo names and logins:
# `example-infra` → `infra`, `sam-example` → `Sam`.
ZSE_NAME_AFFIX=example

# The PR bot: its PRs end with `requested by @login`, and the picker shows
# that person with a robot (`Sam 🤖`). Without the footer: `Botty 🤖`.
ZSE_BOT_LOGIN_RE=example-bot
ZSE_BOT_NAME=Botty
# Automation logins: their PR comments are not news in the review pane.
ZSE_QUIET_LOGIN_RE='^example-bot$|^example-automation$'

# Short repo names in session names (rev-<short>-<n>-…) and repo colours.
ZSE_REPO_SHORT[example-infra]=infra
ZSE_REPO_SHORT[example-services]=svc
ZSE_REPO_COLOR[example-infra]=6fb3a3
ZSE_REPO_COLOR[example-services]=7f9fcf

# Review requests: your team's PRs, the bot's PRs for some owners, and
# the bot's PRs assigned to you (`mine`, drafts too).
ZSE_REQ_SOURCES=(github mine team bot rereview slack)
ZSE_REQ_LABEL[team]=example-team
ZSE_REQ_LABEL[bot]=Botty
ZSE_REQ_LABEL[mine]='Botty for you'
ZSE_REQ_QUERY[team]='team-review-requested:example-org/example-team draft:false -author:app/example-bot -author:app/example-automation'
ZSE_REQ_QUERY[bot]='team-review-requested:example-org/example-team draft:false author:app/example-bot'
ZSE_REQ_QUERY[mine]='author:app/example-bot assignee:@me'
ZSE_REQ_BOT_OWNERS=(sam-example alex-example)
# Team PRs from these authors (your squad) stay listed for 30 days without
# activity (ZSE_REQ_SQUAD_DAYS), not 7. Empty: the ZSE_REQ_BOT_OWNERS people.
#ZSE_REQ_SQUAD=(sam-example alex-example)
ZSE_REQ_LINEAR_SEARCH='is:pr org:example-org archived:false'

# SH requests: PR links in the support channel, only in your shifts
# (an incident.io schedule ID).
ZSE_REQ_SH_CHANNEL='#support'
ZSE_REQ_SCHEDULE=01EXAMPLESCHEDULEID0000000

# Claude status line: a red PROD badge for AWS accounts whose name (the part
# of the profile before the first dot) matches this ERE. Empty: none.
ZSE_AWS_PROD_RE='prod'
