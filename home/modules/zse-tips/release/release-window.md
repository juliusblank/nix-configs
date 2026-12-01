# Release window

**Detected:** the canary is done, the full release has not started, and the 17:00 UTC cut-off is less than 1 h away (or has passed).

**Rules**
- The full release must start before 17:00 UTC (Mon–Thu).
- taktile-services stg / prod do not deploy outside 07:00–18:00 Berlin (Friday until 15:00).
- taktile-infra deploys Mon–Thu 06–17 UTC, Fri 06–12 UTC; holiday freeze 2026-12-23 → 2027-01-03.

**Next steps:** dispatch the full release now (`f`) when the soak is over; otherwise tell the release thread that the release moves to tomorrow.

**Do not:** start a full release after the cut-off.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
