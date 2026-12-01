# Stuck stg module operation

**Detected:** a failed job log has "last deployment failed. Manual intervention required".

**Next steps**
1. Open the stg Admin Panel, modules view, and find the module operation.
2. Retry it, or cancel it.
3. Then re-run the failed jobs (`R`).

**Do not:** re-run the deploy before the module operation is retried or cancelled; it fails again the same way.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
