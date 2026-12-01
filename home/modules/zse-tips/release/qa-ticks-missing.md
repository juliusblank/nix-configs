# QA ticks missing

**Detected:** the `Release QA Check` of the E2E PR failed ("Commit not QAd: …", "Not all checkboxes are checked on release/vX notion page"). The job log no longer names the commits (they go to Slack): open the page with `n`.

**Next steps**
1. Claudius' QA follow-up pings the team SHs. Check its thread.
2. If an author is away, ask the PR approver or a CODEOWNERS member to tick.
3. Migration-only changes can be ticked on stg evidence.
4. When all commits are ticked: re-run the Release QA Check (`R`), tick the 2 sign-off boxes, merge the E2E PR.

**Do not:** tick commits for other people without evidence, or merge the E2E PR with the check red.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
