# AWS infrastructure

> **STATUS: BLOCKED.** AWS provisioning has not started. It is gated on account
> security prerequisites (root MFA and IAM Identity Center) that are not yet
> confirmed. See [project-status.md](project-status.md). This repository does
> **not** create AWS resources.

This page is the high-level map. The detailed, operational guidance already
lives under [`infrastructure/aws/`](../infrastructure/aws/):

- [aws/README.md](../infrastructure/aws/README.md) — overview & ordering.
- [aws/iam.md](../infrastructure/aws/iam.md) — identity, instance role, least
  privilege.
- [aws/ec2-setup.md](../infrastructure/aws/ec2-setup.md) — instance, Ubuntu
  24.04, storage.
- [aws/security-groups.md](../infrastructure/aws/security-groups.md) — ingress
  rules (443, restricted SSH).
- [aws/monitoring.md](../infrastructure/aws/monitoring.md) — CloudWatch /
  CloudTrail.

## Target shape (MVP)

- **Region:** eu-west-1.
- **Compute:** one EC2 instance, Ubuntu 24.04, Python 3.12.
- **Access:** no stored AWS keys — the instance uses an **IAM instance role**
  for S3 backups and CloudWatch. SSH restricted to an approved source IP (or
  SSM Session Manager). Never `0.0.0.0/0` for SSH.
- **Network:** security group allows 443 (and 80 only to redirect). Gunicorn
  binds to `127.0.0.1` only; PostgreSQL is not publicly reachable.
- **Backups:** `backup_db.sh` -> `s3://<bucket>/backups/` via the instance role.
- **Telemetry:** CloudWatch for logs/metrics; CloudTrail for API audit.

## Prerequisites before any provisioning (blockers)

1. **Enable MFA on the AWS root account** and stop using root for daily work.
2. **Set up IAM Identity Center** (or at least an IAM admin user with MFA) for
   human access.
3. Set an **AWS Budget alert** — EC2, public IPv4, EBS, data transfer, and
   CloudWatch retention all cost money.

Until items 1-2 are confirmed, AWS work stays **Blocked** and no resources are
created from this repository.
