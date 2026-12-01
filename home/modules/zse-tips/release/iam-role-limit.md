# IAM role limit

**Detected:** the deploy logs print "IAM role gate passed. IAM roles in DP 01: 8,727 of 10,000". Watch it as a trend (PCS-15219).

**Next steps**
1. Note the count in the release report.
2. When it grows towards the limit, raise it with the Platform team (PCS-15219).

**Do not:** treat a passed gate as a problem; it is information.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
