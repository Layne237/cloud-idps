# Team responsibilities

Three members. Each owns specific Django apps and a working branch. Edit only
your own apps unless you coordinate; `config/settings.py` already registers
every app so nobody needs to touch it to add their module.

## Member 1 — Team lead / DevOps

**Branch:** `member1/infra-devops`

- Project foundation: Django skeleton, settings, CI, repo structure.
- `apps/core` — health check and shared helpers (e.g. `get_client_ip`).
- Deployment: Nginx, systemd, deploy/backup scripts, deployment contract.
- AWS infrastructure and account security (currently blocked).
- Documentation and git workflow.

## Member 2 — Backend / IDPS engine

**Branch:** `member2/backend-idps`

Owns the detection & prevention pipeline:

- `apps/accounts` — authentication / users.
- `apps/security_events` — event ingestion, validation, storage.
- `apps/detection` — the engine evaluating rules R1-R5.
- `apps/prevention` — blocking and rate-limiting actions.
- `apps/alerts` — alert generation and delivery.
- `apps/dashboard` — operator dashboard UI.

Reference: [detection-and-prevention.md](detection-and-prevention.md). Use
`apps.core.net.get_client_ip` for the client IP; do not read headers directly.

## Member 3 — Cryptography / Testing

**Branch:** `member3/crypto-testing`

- `apps/cryptography_service` — authenticated ECDH secure channel
  (X25519 + Ed25519 + HKDF + AES-GCM).
- Test coverage across modules, especially crypto round-trip and anti-replay.

Reference: [cryptography-design.md](cryptography-design.md).

## Shared rules

- Follow [git-workflow.md](git-workflow.md): feature branches, PRs, Conventional
  Commits, and **never commit secrets**.
- Pull `main` into your branch daily (`git pull origin main`).
- Keep `project-status.md` honest — mark things done only when they exist and
  pass tests.
