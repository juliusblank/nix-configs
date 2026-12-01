# taktile-infra deploy failed

**Detected:** the newest completed `deploy-to-prod.yaml` run of taktile-infra failed. Slack: "Taktile Infra Deployment Failed" in #releases-taktile-infra.

**How it works:** one deploy-to-prod run (~353 jobs, one concurrency group) applies every unit with `terragrunt apply -auto-approve`. A newer green run means main is applied.

**Next steps**
1. Read the failed job and step (shown in the list).
2. A lock error: `release-state-lock.yaml` releases a Terragrunt lock (manual dispatch).
3. Otherwise get a fix merged; the next run applies it.

**Do not:** re-run an old failed run when a newer run already started; it applies an older main.

Runbook: https://app.notion.com/p/3090a226e5be807795deea48ef48e065 (its times are 1 h off: the crons run at 06:23 and 09:23 UTC).
