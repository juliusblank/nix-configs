# Tag CI failure

**Detected:** the `ci-orchestrator.yaml` run of today's tag (`vYYYY-MM-DD`) failed, or there is no tag for today by 06:00 UTC. The bot posts "Failing tests are blocking the readiness of the new release candidate release/vX".

**Next steps**
1. Re-run the failed jobs once (`R`).
2. If the same test fails again, the failure is deterministic: get a fix merged on main.
3. Cherry-pick the fix onto `release/vYYYY-MM-DD` (shell pane, below) and tag `vYYYY-MM-DD.N`. Tag without waiting for the branch CI.

**Prior art:** post-mortem PM-180 https://app.notion.com/p/2a70a226e5be802394dce19a2456d4e1

**Do not:** re-run a third time. A test that failed twice needs a fix, not luck (PM-180).

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
