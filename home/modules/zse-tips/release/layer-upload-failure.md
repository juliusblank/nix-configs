# Layer upload failure

**Detected:** a failed job with `upload-layers` in its name or log ("base-upload-layers: failure").

**Next steps**
1. The self-hosted runner lost its connection. Re-run the failed jobs (`R`).
2. If it fails again on the same runner, ask in #team-platform whether the runner pool is healthy.

**Do not:** change the release branch for this; it is an infrastructure failure, not a code failure.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
