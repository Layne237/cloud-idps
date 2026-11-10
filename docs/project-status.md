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
| Test suite + pytest config | M1 | **Done** | 27 tests passing (7 foundation + 20 detection/prevention) |
| CI (GitHub Actions, Python 3.12) | M1 | **Done** | check + migration drift + pytest |
| Deployment templates (Nginx/systemd/scripts) | M1 | **Done** | Templates with placeholders; not yet run on EC2 |
| Documentation set | M1 | **Done** | Overview, architecture, crypto, rules, workflow |
| `events` (event store) | M2/M3 | **Done** | `Event` model + admin; tested |
| `detection` engine (failed-login, flood, probe) | M3 | **Done** | rules + dedup + alerts; tested |
| `prevention` (IP block/expiry/unblock) | M5 | **Done** | middleware + services + signal; tested |
| `dashboard` (`/idps/`) | M5 | **Done** | stats, alerts, blocks, manual block/unblock; tested |
| `demo` (stand-in login + event logger) | — | **In progress** | Temporary; replace with M2's real collector/login |
| `accounts` (auth/users) | M2 | **Not started** | Empty skeleton registered; replaces `demo` login |
| `alerts` app | M2 | **Not started** | Empty skeleton registered (detection writes Alert rows today) |
| `cryptography_service` (secure channel) | M4 | **Not started** | Design written; no code |
| Crypto & anti-replay tests | M4 | **Not started** | Design specifies required tests |
| AWS provisioning (EC2, IAM, SG, S3, CW) | M1 | **Blocked** | Root MFA + IAM Identity Center unconfirmed |
| Production deployment on EC2 | M1 | **Blocked** | Depends on AWS provisioning |
| TLS / domain | M1 | **Not started** | certbot step documented; needs a domain |

## Current blockers

- **AWS account security not confirmed.** No AWS resources will be created until
  root MFA is enabled and IAM Identity Center (or an MFA-protected IAM admin) is
  set up, and a Budget alert exists. See
  [aws-infrastructure.md](aws-infrastructure.md).

## Honest summary

The shared foundation is complete and verified, and Members 3 & 5's detection,
prevention, and dashboard work is now integrated into it: a runnable, tested
Django project (27 tests) with security-hardened settings, a health endpoint,
the IDPS detect→alert→block chain, an operator dashboard, CI, and deployment
templates. Still outstanding: Member 2's real event collector/login (a `demo`
stand-in is wired up today) and Member 4's cryptography module. AWS remains
blocked on account-security prerequisites.
