# Project status

_Last updated: 2026-11-10. Nothing is marked **Done** unless it exists in the
repository and its tests pass._

## Legend

**Done** = implemented and verified · **In progress** = started, not complete ·
**Not started** = no code yet · **Blocked** = waiting on an external prerequisite.

## Status table

| Area | Owner | Status | Notes |
|------|-------|--------|-------|
| Project skeleton (Django 5.2, `config`) | M1 | **Done** | `check` clean; runs locally |
| Env-based settings (django-environ) | M1 | **Done** | Secure defaults; `check --deploy` clean with DEBUG=False |
| `core` app — `/health/` endpoint | M1 | **Done** | Returns 200 + DB status; tested |
| `core` app — `get_client_ip` helper | M1 | **Done** | Anti-spoofing; tested |
| Test suite + pytest config | M1 | **Done** | 7 tests passing |
| CI (GitHub Actions, Python 3.12) | M1 | **Done** | check + migration drift + pytest |
| Deployment templates (Nginx/systemd/scripts) | M1 | **Done** | Templates with placeholders; not yet run on EC2 |
| Documentation set | M1 | **Done** | Overview, architecture, crypto, rules, workflow |
| `accounts` (auth/users) | M2 | **Not started** | Empty skeleton registered |
| `security_events` (ingest/store) | M2 | **Not started** | Empty skeleton registered |
| `detection` engine (R1-R5) | M2 | **Not started** | Thresholds defined in settings |
| `prevention` (block/rate-limit) | M2 | **Not started** | Empty skeleton registered |
| `alerts` | M2 | **Not started** | Empty skeleton registered |
| `dashboard` | M2 | **Not started** | Empty skeleton registered |
| `cryptography_service` (secure channel) | M3 | **Not started** | Design written; no code |
| Crypto & anti-replay tests | M3 | **Not started** | Design specifies required tests |
| AWS provisioning (EC2, IAM, SG, S3, CW) | M1 | **Blocked** | Root MFA + IAM Identity Center unconfirmed |
| Production deployment on EC2 | M1 | **Blocked** | Depends on AWS provisioning |
| TLS / domain | M1 | **Not started** | certbot step documented; needs a domain |

## Current blockers

- **AWS account security not confirmed.** No AWS resources will be created until
  root MFA is enabled and IAM Identity Center (or an MFA-protected IAM admin) is
  set up, and a Budget alert exists. See
  [aws-infrastructure.md](aws-infrastructure.md).

## Honest summary

The shared foundation is complete and verified: a runnable, tested Django
project with security-hardened settings, a health endpoint, CI, and deployment
templates. The IDPS detection/prevention features and the cryptography module
are **not yet built** — they are the next work for Members 2 and 3. AWS is
blocked on account-security prerequisites.
