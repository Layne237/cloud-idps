# Team responsibilities

**Five members.** Each owns specific Django apps and a working branch. Edit only
your own apps unless you coordinate; `config/settings.py` already registers every
app so nobody needs to touch it to add their module.

The authoritative cross-app agreements (model fields, middleware order, URL map,
the one client-IP resolver, which settings each member owns) live in
[integration-contract.md](integration-contract.md). Read it before wiring your
app to another member's.

## Member 1 — Team lead / DevOps

**Branch:** `member1/infra-devops`

- Project foundation: Django skeleton, `config/settings.py`, CI, repo structure.
- `apps/core` — health check (`/health/`) and shared helpers, including the one
  client-IP resolver `apps.core.net.get_client_ip` (every app must use it).
- Deployment: Nginx, systemd, deploy/backup scripts, deployment contract.
- AWS infrastructure and account security (currently blocked).
- Documentation and git workflow.

## Member 2 — Backend / login & event collection

**Branch:** `member2/backend-idps`

- `apps/accounts` — real authentication / users (replaces the `demo` login).
- `apps/events` — the `Event` store (schema, admin, validation). Shared with M3,
  who reads it; M2 owns the final field list.
- The **event-collection middleware**: record each request as an `Event` and call
  `apps.detection.engine.evaluate_ip(ip)` after saving. The `apps/demo` app is a
  temporary stand-in for exactly this — when M2's real login + collector land,
  `demo` is deleted (see the contract, §7).
- Use `apps.core.net.get_client_ip` for the client IP; never read headers directly.

## Member 3 — Detection

**Branch:** `member3/detection`

- `apps/detection` — the detection engine: rules (`failed_login`, `request_flood`,
  `path_probing`), de-duplication, and the `Alert` model other members read.
- Raises the `alert_raised` signal that prevention listens for.
- Reads `apps/events` (`Event`); tune thresholds via `IDPS_DETECTION` in settings.
- Reference: [detection-and-prevention.md](detection-and-prevention.md).

## Member 4 — Cryptography

**Branch:** `member4/crypto`

- `apps/cryptography_service` — authenticated ECDH secure channel
  (X25519 + Ed25519 + HKDF + AES-GCM) for agent-to-collector traffic.
- Test coverage for the crypto round-trip and anti-replay.
- Reference: [cryptography-design.md](cryptography-design.md).

## Member 5 — Prevention & dashboard

**Branch:** `member5/prevention-dashboard`

- `apps/prevention` — `BlockIPMiddleware` (first in `MIDDLEWARE`), blocking
  services, auto-expiry, allowlist, and the `on_alert_raised` signal handler.
- `apps/dashboard` — the operator dashboard at `/idps/` (stats, alerts, blocks,
  manual block/unblock).
- Tune behaviour via `IDPS_PREVENTION` in settings. Use
  `apps.core.net.get_client_ip`; never read headers directly.

## Shared rules

- Follow [git-workflow.md](git-workflow.md): feature branches, PRs, Conventional
  Commits, and **never commit secrets**.
- Every PR targets `main`, needs **one review** and **green CI** before merge.
- Pull `main` into your branch daily (`git pull origin main`).
- The client IP comes from `apps.core.net.get_client_ip` only — no raw
  `REMOTE_ADDR` or `X-Forwarded-For` reads anywhere.
- Keep [project-status.md](project-status.md) honest — mark things done only when
  they exist and pass tests.
