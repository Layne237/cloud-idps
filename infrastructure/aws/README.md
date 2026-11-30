# AWS infrastructure (as code)

Run order and context: [docs/deployment.md](../../docs/deployment.md).
Design and least privilege: [docs/aws-infrastructure.md](../../docs/aws-infrastructure.md).

| File | Runs on | Purpose |
|------|---------|---------|
| `provision.sh` | Laptop / Codespace (SSO profile) | Idempotent subcommands: `budget`, `bucket`, `trail`, `role`, `logs`, `alarms`, `sg-audit`, `status`, `all` |
| `install-cloudwatch-agent.sh` | EC2 (sudo) | Installs the agent and applies `cloudwatch/amazon-cloudwatch-agent.json` |
| `policies/ec2-trust-policy.json` | — | Lets EC2 assume the instance role |
| `policies/ec2-instance-policy.json` | — | Least-privilege permissions (logs, CWAgent metrics, S3 backups without delete) |
| `policies/s3-bucket-policy.json` | — | TLS-only access; CloudTrail write access to `cloudtrail/` |
| `policies/s3-lifecycle.json` | — | Backups expire after 30 days, trail logs after 90 |
| `policies/budget*.json` | — | Monthly budget and its 50/80/100% + forecast alerts |
| `cloudwatch/amazon-cloudwatch-agent.json` | — | Log files and memory/disk metrics to ship |

Templates use `__ACCOUNT_ID__`, `__REGION__`, `__BUCKET__`, `__BUDGET_USD__`
and `__ALERT_EMAIL__`; `provision.sh` fills them in at run time, so no account
identifiers are committed.

Older reference notes kept for the report: [ec2-setup.md](ec2-setup.md),
[security-groups.md](security-groups.md), [iam.md](iam.md),
[monitoring.md](monitoring.md).

Never paste credentials, account IDs or instance IPs into tracked files or
GitHub issues.
