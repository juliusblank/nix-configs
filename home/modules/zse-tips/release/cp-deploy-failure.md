# CP deploy failure (taktile-services)

**Detected:** the newest `CP - Full Deployment` (`cp-serverless-full.yaml`) run failed. Slack: "Deployment of commit … failed" in #releases-taktile-services.

**Next steps**
1. Check whether `flow-api-http-500-errors` was in ALARM before the deploy. If so, re-run when the alarm is OK.
2. A newer successful prod deploy supersedes older failures: nothing to do then.

**Prior art:** PM-180 https://app.notion.com/p/2a70a226e5be802394dce19a2456d4e1

**Do not:** re-run blindly after a rollback with a real 5xx spike (PM-180).

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
