# E2E PR not merged before the cron

**Detected:** the E2E PR (label `release-process`) is still open on a release day, or its checks fail. The scheduler then fails with "The default release version should correspond to today's date".

**Next steps**
1. Get the E2E PR green and merge it.
2. Dispatch the canary (`c`).
3. Wait 1 h (the soak).
4. Dispatch the full release (`f`) before 17:00 UTC.

**Do not:** dispatch the full release before the soak ends (`f` refuses), or after 17:00 UTC.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
