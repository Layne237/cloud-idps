# Project overview

## What this is

Cloud IDPS is an academic, **application-level** Intrusion Detection &
Prevention System built as a Django web application and deployed on AWS EC2. It
observes authenticated application events (logins, requests, admin access),
detects suspicious patterns with a small set of rules, and can automatically
prevent abuse (block or rate-limit an offending client).

## Scope boundary (important)

This is **not** a network/packet IDS (it is not Snort/Suricata). It does not
sniff raw packets or inspect traffic below the application layer. It reasons
about events the Django application itself records. Secure agent-to-collector
communication is protected with authenticated ECDH + AES-GCM (design stage).

## Goals

- Collect and store security-relevant events reliably.
- Detect five classes of abuse (rules R1-R5) within time windows.
- Prevent abuse automatically where it is safe to do so (R1 block, R2
  rate-limit), and alert for the rest.
- Present findings on an operator dashboard.
- Run securely on a single hardened EC2 instance behind Nginx + TLS.

## Stack

| Layer | Choice |
|-------|--------|
| Language | Python 3.12 |
| Framework | Django 5.2 LTS |
| App server | Gunicorn (loopback :8000) |
| Reverse proxy / TLS | Nginx + Let's Encrypt |
| Database | PostgreSQL 16 (SQLite for local dev) |
| Crypto | X25519 + Ed25519 + HKDF-SHA256 + AES-256-GCM (design) |
| Host | AWS EC2, Ubuntu 24.04, eu-west-1 |
| CI | GitHub Actions (Python 3.12) |

## Team & modules

Three members (see [team-responsibilities.md](team-responsibilities.md)):

- **Member 1 — Team lead / DevOps:** project foundation, `core` app (health,
  shared helpers), CI, deployment, AWS, documentation.
- **Member 2 — Backend / IDPS:** accounts, security_events, detection,
  prevention, alerts, dashboard.
- **Member 3 — Crypto / Testing:** cryptography_service (secure channel) and
  test coverage.

## Where to go next

- [architecture.md](architecture.md) — system & event-flow diagrams.
- [cryptography-design.md](cryptography-design.md) — secure channel design.
- [detection-and-prevention.md](detection-and-prevention.md) — rules R1-R5.
- [project-status.md](project-status.md) — honest current status.
- [git-workflow.md](git-workflow.md) — branches, PRs, commit rules.
