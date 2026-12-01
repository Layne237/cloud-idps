# Project status

_Last updated: 2026-11-30. Owners follow the 3-member plan: M1 Lancelot (lead, cloud/DevOps), M2 backend/IDPS, M3 crypto/testing. Nothing is marked **Done** unless it exists in the
repository and its tests pass._

## Legend

**Done** = implemented and verified · **In progress** = started, not complete ·
**Not started** = no code yet · **Blocked** = waiting on an external prerequisite ·
**Ready to run** = scripted and verified locally, to be executed/confirmed on EC2.

## Status table

| Area | Owner | Status | Notes |
|------|-------|--------|-------|
| Project skeleton (Django 5.2, `config`) | M1 | **Done** | `check` clean; runs locally |
| Env-based settings (django-environ) | M1 | **Done** | Secure defaults; `check --deploy` clean with DEBUG=False |
| `core` app — `/health/` endpoint | M1 | **Done** | Returns 200 + DB status; tested |
| `core` app — `get_client_ip` helper | M1 | **Done** | Anti-spoofing; tested |
| Test suite + pytest config | M1 | **Done** | 31 tests passing on SQLite and PostgreSQL 16 |
| CI (GitHub Actions, Python 3.12) | M1 | **Done** | SQLite tests, PostgreSQL 16 tests, `check --deploy` (DEBUG=False), shellcheck, JSON, secrets guard |
| EC2 bootstrap (PostgreSQL, Gunicorn/systemd, Nginx, Let's Encrypt) | M1 | **Ready to run** | `bootstrap-ec2.sh`; SQL, migrations, prod settings and proxy path verified locally on PostgreSQL 16 |
| Deploy / rollback (`deploy.sh`, `manage.sh`) | M1 | **Done** | Fixed crash (manage.py ran without env); rollback via `SKIP_PULL=1` |
| Client IP behind Nginx (integration fix) | M1 | **Done** | All traffic appeared as allowlisted 127.0.0.1 so nothing could be blocked; fixed + 3 regression tests |
| Documentation set | M1 | **Done** | Overview, architecture, crypto, rules, workflow |
| `events` (event store) | M2 | **Done** | `Event` model + admin; tested |
| `detection` engine (failed-login, flood, probe) | M2 | **Done** | rules + dedup + alerts; tested |
| `prevention` (IP block/expiry/unblock) | M2 | **Done** | middleware + services + signal; tested |
| `dashboard` (`/idps/`) | M2 | **Done** | stats, alerts, blocks, manual block/unblock; tested |
| `demo` (stand-in login + event logger) | — | **In progress** | Temporary; replace with M2's real collector/login |
| `accounts` (auth/users) | M2 | **Not started** | Empty skeleton registered; replaces `demo` login |
| `alerts` app | M2 | **Not started** | Empty skeleton registered (detection writes Alert rows today) |
| `cryptography_service` (secure channel) | M3 | **Not started** | Design written; no code |
| Crypto & anti-replay tests | M3 | **Not started** | Design specifies required tests |
| AWS account set-up, EC2 instance | M1 | **Done** | Done by Lancelot in the console (per team lead) |
| IAM role, S3, CloudTrail, log groups, alarms, Budget | M1 | **Ready to run** | `infrastructure/aws/provision.sh` (idempotent; `status` shows what exists) |
| CloudWatch agent | M1 | **Ready to run** | `install-cloudwatch-agent.sh` + config in repo |
| Daily S3 backups + restore test | M1 | **Ready to run** | Timer + `restore_db.sh --test`; backup/restore verified locally |
| Verification evidence (T-12, T-13, T-14, security checklist) | M1 | **Ready to run** | `verify-deployment.sh` (remote / host); see `m1-evidence-checklist.md` |
| Production deployment on EC2 (HTTPS live) | M1 | **In progress** | Confirm with `verify-deployment.sh remote` and record the output |
| TLS / domain | M1 | **Ready to run** | DuckDNS name + Let's Encrypt via bootstrap (auto-renew) |

## Current blockers

- None for Member 1. Remaining M1 work is executing the scripted steps on EC2
  in the order of [deployment.md](deployment.md) and saving the evidence.

## Honest summary

The foundation, detection, prevention and dashboard are integrated and tested
(31 tests, SQLite and PostgreSQL 16). Member 1's remaining infrastructure is
now code in the repository: server bootstrap to HTTPS, AWS account resources,
monitoring, backups with a restore test, and a verification script for the
Member 1 test cases. These were verified locally (PostgreSQL 16, production
settings, proxy headers, backup/restore) but have **not yet been confirmed on
the EC2 instance**; rows stay "Ready to run" until their evidence is in
`docs/evidence/`. Still outstanding outside M1: Member 2's real event
collector/login (the `demo` stand-in is wired up) and Member 3's cryptography
module.
