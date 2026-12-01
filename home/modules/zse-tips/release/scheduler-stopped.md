# Scheduler stopped / manual dispatch

**Detected:** a `ws-release-scheduler.yaml` run failed today ("Skipping scheduled full release … less than 1 hour ago", or the default version is not today's).

**Next steps**
1. Fix the cause (usually the E2E PR, see that tip).
2. Dispatch the canary (`c`), wait 1 h, dispatch the full release (`f`) before 17:00 UTC.
3. Note in the release thread that the release ran by hand.

**Do not:** dispatch canary and full back to back; the scheduler skips a full release less than 1 h after the canary.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
