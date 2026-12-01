# Fleet rollout halted / stragglers

**Detected:** the `Deploy workspaces` run of a `release/` ref failed ("One or more workspaces upgrades failed on <env>", "Stopping further processing due to failure"), or the pages data shows failed or stopped prod workspaces after the rollout.

**Next steps**
1. Most listed workspaces never started: the run stopped at the first failure.
2. Read the Claudius delta in the release thread (which workspaces failed and why).
3. Fix the cause of the first failure, then re-run Deploy workspaces (`R`).

**Do not:** count the listed workspaces as broken; only the first one failed.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
