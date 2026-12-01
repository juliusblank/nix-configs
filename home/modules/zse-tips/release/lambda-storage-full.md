# Lambda code storage full

**Detected:** a failed job log has "Code storage limit exceeded".

**Next steps**
1. One owner per cleanup: announce in the release thread that you do it, so two people do not clean up at the same time.
2. prod: run `cleanup_old_lambda_versions.py` (it keeps 60–75 days; PCS-15253).
3. dev: lower the janitor `VersionsToKeep` (taktile-infra#7950, PCS-15934).
4. Re-run the failed deploys (`R`), then retry the failed module operations.

**Do not:** start a second cleanup in parallel, or delete versions that a live alias still uses.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
