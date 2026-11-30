# Member 1 evidence checklist

What Member 1 must show for the report and demo, and the exact command or
screenshot that proves each item. Save outputs and screenshots in
`docs/evidence/` with the date in the file name. Record what actually happened;
never fill a row from expectation.

## Minimum security checklist (plan §10)

| # | Item | How it is proved | Evidence file | Done |
|---|------|------------------|---------------|------|
| S1 | Root MFA on, no root access keys, daily work via Identity Center | IAM → Security recommendations screenshot | `iam-root-mfa.png` | [ ] |
| S2 | DEBUG=False, ALLOWED_HOSTS, CSRF_TRUSTED_ORIGINS, HTTPS + HSTS, Secure/HttpOnly cookies | `verify-deployment.sh remote` (headers) + `host` (DEBUG, check --deploy) | `verify-remote-*.txt`, `verify-host-*.txt` | [ ] |
| S3 | PostgreSQL bound to localhost; 5432 closed in SG | `host`: "port 5432 loopback only"; `remote`: "port 5432 refused/filtered"; `provision.sh sg-audit` | same + `sg-audit-*.txt` | [ ] |
| S4 | Instance role least privilege (SSM + CloudWatch + backups) | IAM role → Permissions screenshot; policy JSON in repo | `iam-role.png` | [ ] |
| S5 | CloudTrail on; S3 bucket private and encrypted | `provision.sh status`; S3 → Permissions screenshot | `cloudtrail.png`, `s3-bucket.png` | [ ] |
| S6 | OS and pip packages patched; logs contain no secrets | `host`: "no pending security updates", T-14 rows | `verify-host-*.txt` | [ ] |
| S7 | Backup created and restore tested | `restore_db.sh --test` → "RESTORE TEST PASSED" | `restore-test-*.txt` | [ ] |

## Member 1 test cases (plan §9)

| ID | Action | Expected | Command | Actual result |
|----|--------|----------|---------|---------------|
| T-12 | `sudo systemctl restart cloud-idps` | Service returns, data persists | `verify-deployment.sh host` (T-12 section) | |
| T-13 | Connect to 5432 / 8000 from the internet | Refused | `verify-deployment.sh remote` (T-13 section) | |
| T-14 | grep logs for keys/secrets | Nothing found | `verify-deployment.sh host` (T-14 section) | |

## Screenshots for the report (Day 7)

1. EC2 instance summary (state, type, AZ, IAM role attached).
2. Security group inbound rules.
3. Browser padlock on `https://<domain>/health/` showing the certificate.
4. CloudWatch → Log groups `/cloud-idps/*` with retention 14 days.
5. CloudWatch Logs Insights on `/cloud-idps/app` during a brute-force run:
   `fields @timestamp, @message | filter @message like /BLOCKED/ | sort @timestamp desc`.
6. CloudWatch alarm `cloud-idps-ip-blocked` in ALARM state + the SNS e-mail.
7. CloudTrail → Event history filtered by event source `ec2.amazonaws.com`.
8. S3 bucket `backups/` listing + bucket Permissions tab (public access blocked).
9. AWS Budgets page with the three thresholds.
10. GitHub Actions run with all three CI jobs green.

## Demo segment owned by Member 1 (≈ 3 of the 12 minutes)

1. **Architecture (45 s):** the diagram in [aws-infrastructure.md](aws-infrastructure.md).
   One instance, Nginx → Gunicorn → PostgreSQL on loopback, only 80/443 public.
2. **HTTPS + health (15 s):** open `https://<domain>/health/`, show the padlock.
3. *(Members 2 and 3 run detection, prevention and crypto.)*
4. **CloudWatch evidence (60 s):** right after the brute-force run, open Logs
   Insights with query 5 above, then the `cloud-idps-ip-blocked` alarm and
   its e-mail.
5. **CloudTrail evidence (30 s):** Event history, e.g. the `AssociateIamInstanceProfile`
   or `StartInstances` call, to show the account is audited.
6. **Limitations (30 s):** single instance (no HA), application-layer scope
   only, DuckDNS name, alarms notify but never change AWS automatically.

Fallback: record steps 2, 4 and 5 beforehand in case the network fails.

## Report sections Member 1 writes

- Design: deployment architecture, network rules, IAM least privilege
  (source: [aws-infrastructure.md](aws-infrastructure.md)).
- Implementation: bootstrap and deploy pipeline, systemd hardening, TLS,
  backups, monitoring (source: [deployment.md](deployment.md) and scripts).
- Testing: S1–S7, T-12–T-14 with the actual outputs above.
- Integration finding: the client-IP bug found and fixed during integration
  (all traffic appeared as 127.0.0.1 behind Nginx, so blocks could never fire;
  fixed in `apps/prevention/services.py`, covered by regression tests).
