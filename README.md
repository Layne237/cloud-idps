# Cloud IDPS

Cloud IDPS is an academic **application-level** Intrusion Detection & Prevention
System built with Django and deployed on AWS EC2. It records security-relevant
application events, detects suspicious patterns with a small rule set (R1-R5),
and can automatically block or rate-limit abusive clients. Secure
agent-to-collector communication is designed around authenticated ECDH + AES-GCM.

> **Status (2026-11-30):** foundation, detection, prevention and dashboard are
> integrated and tested (31 tests on SQLite and PostgreSQL 16). Deployment is
> fully scripted: `infrastructure/aws/provision.sh` (AWS account resources) and
> `infrastructure/deployment/bootstrap-ec2.sh` (server to HTTPS). Member 2's
> real collector and Member 3's cryptography module are still outstanding. See
> [docs/project-status.md](docs/project-status.md) and the
> [deployment runbook](docs/deployment.md).

## Scope boundary

This is **not** a network/packet IDS (not Snort/Suricata). It does not inspect
raw packets; it reasons about events the Django application records at the
application layer.

## Stack

Python 3.12 · Django 5.2 LTS · Gunicorn · Nginx + TLS · PostgreSQL 16 (SQLite
for local dev) · AWS EC2 (Ubuntu 24.04, eu-west-1) · GitHub Actions CI.

## Quick start

Requires **Python 3.12**. Clone the repo, then:

### Windows (PowerShell)

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt

# Local dev needs DEBUG + any SECRET_KEY (prod requires a real secret):
copy .env.example .env     # then edit values
$env:DEBUG = "True"; $env:SECRET_KEY = "dev-not-secret"

python manage.py migrate
python manage.py runserver
```

### Linux / macOS

```bash
python3.12 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt

cp .env.example .env       # then edit values
export DEBUG=True SECRET_KEY=dev-not-secret

python manage.py migrate
python manage.py runserver
```

Then check the health endpoint:

```bash
curl http://127.0.0.1:8000/health/
# {"status": "ok", "database": "ok"}
```

## Running tests

```bash
# DEBUG=True + a SECRET_KEY must be set (see above), then:
pytest -q
```

See [docs/testing.md](docs/testing.md) for details and CI behaviour.

## Repository structure

```text
cloud-idps/
├── config/                 # Django project (settings, urls, wsgi, asgi)
├── apps/
│   ├── core/               # health check + shared helpers (M1)
│   ├── events/             # security Event store + admin (M2)
│   ├── detection/          # detection engine: rules, alerts, dedup (M2)
│   ├── prevention/         # IP blocking middleware + services (M2)
│   ├── dashboard/          # operator dashboard at /idps/ (M2)
│   ├── demo/               # stand-in login + event logger (temp, → M2)
│   ├── accounts/           # auth / users (M2, skeleton)
│   ├── alerts/             # alerting (M2, skeleton)
│   └── cryptography_service/  # secure channel (M3, skeleton)
├── tests/                  # foundation tests (health, client IP, settings)
├── simulate_attacks.py     # manual attack simulator (brute/flood/probe)
├── templates/  static/     # Django templates and static sources
├── infrastructure/
│   ├── aws/                # provision.sh, IAM/S3 policies, CloudWatch agent
│   ├── deployment/         # bootstrap-ec2.sh, deploy.sh, manage.sh, backup/restore, verify
│   ├── nginx/              # HTTPS config + temporary HTTP-only config
│   ├── logrotate/          # app log rotation
│   └── systemd/            # cloud-idps.service, backup service + timer
├── docs/                   # overview, architecture, crypto, rules, status…
├── .github/workflows/      # CI
├── requirements.txt / requirements-dev.txt
└── manage.py
```

The Django admin is served at **`/site-admin/`**; the operator dashboard is at
**`/idps/`**. The `/admin/` path is deliberately left unrouted as a trap for the
path-probing detection rule.

## Team & branches

| Member | Role | Branch |
|--------|------|--------|
| Member 1 | Team lead / DevOps | `member1/infra-devops` |
| Member 2 | Backend / IDPS engine | `member2/backend-idps` |
| Member 3 | Cryptography / Testing | `member3/crypto-testing` |

See [docs/team-responsibilities.md](docs/team-responsibilities.md) and
[docs/git-workflow.md](docs/git-workflow.md).

## Security

Never commit credentials, private keys, `.env` files, or `SECRET_KEY` values —
they are gitignored. Use an AWS instance role (not stored keys), restrict SSH to
an approved source address, and serve the app over HTTPS. See
[docs/security.md](docs/security.md) and
[infrastructure/aws/iam.md](infrastructure/aws/iam.md).

## Deployment

Step-by-step: [docs/deployment.md](docs/deployment.md). AWS design and least
privilege: [docs/aws-infrastructure.md](docs/aws-infrastructure.md). Evidence
for the report: [docs/m1-evidence-checklist.md](docs/m1-evidence-checklist.md).

`provision.sh` creates chargeable AWS resources only when you run its
subcommands; a Budget with e-mail alerts is part of it. Stop the instance when
idle.

## Documentation

Start at [docs/project-overview.md](docs/project-overview.md), then
[docs/architecture.md](docs/architecture.md) (system & event-flow diagrams),
[docs/cryptography-design.md](docs/cryptography-design.md),
[docs/detection-and-prevention.md](docs/detection-and-prevention.md), and
[docs/project-status.md](docs/project-status.md).
