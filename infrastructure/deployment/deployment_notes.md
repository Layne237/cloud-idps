# Deployment contract & runbook

Authoritative deployment reference for Cloud IDPS. The application is now a
concrete Django project (not "pending"), so the previously open values are
fixed below. The scripts in this folder are still templates for a **reviewed**
Ubuntu 24.04 EC2 host; they do not create AWS resources.

## Deployment contract (fixed values)

| Item | Value |
|------|-------|
| Python | 3.12 |
| Django settings module | `config.settings` |
| WSGI application | `config.wsgi` |
| App directory | `/srv/cloud-idps` |
| Virtualenv | `/srv/cloud-idps/.venv` |
| Service user / group | `idps` / `idps` |
| systemd service | `cloud-idps` |
| Env file (secrets) | `/etc/cloud-idps/cloud-idps.env` (root:idps, 0640) |
| Gunicorn bind | `127.0.0.1:8000` (loopback only) |
| Gunicorn workers | 3 |
| Health endpoint | `GET /health/` -> 200 `{"status":"ok",...}` |
| Static root | `/srv/cloud-idps/staticfiles` (served by Nginx at `/static/`) |
| Database | PostgreSQL 16 (`DATABASE_URL`) |
| Region | eu-west-1 |

## Required environment variables

Set these in `/etc/cloud-idps/cloud-idps.env` (see `.env.example` for the full
list and placeholder values). At minimum for production:

```
SECRET_KEY=<50+ random chars, generated on the host, never committed>
DEBUG=False
ALLOWED_HOSTS=__DOMAIN__
CSRF_TRUSTED_ORIGINS=https://__DOMAIN__
DATABASE_URL=postgres://idps:__DB_PASSWORD__@127.0.0.1:5432/cloud_idps
SECURE_SSL_REDIRECT=True
SECURE_HSTS_SECONDS=2592000
```

## First-time setup (outline)

1. `setup-ubuntu.sh` — install host packages (Nginx, build tools, Python).
2. Create the `idps` user and `/srv/cloud-idps`; check out the repo there.
3. Create `.venv` with Python 3.12 and `pip install -r requirements.txt`.
4. Write `/etc/cloud-idps/cloud-idps.env` (root:idps, `chmod 0640`).
5. Install the systemd unit from `infrastructure/systemd/cloud-idps.service`,
   then `systemctl daemon-reload && systemctl enable --now cloud-idps`.
6. Install `infrastructure/nginx/cloud-idps.conf` (replace `__DOMAIN__`),
   `nginx -t`, then obtain TLS with `certbot --nginx -d __DOMAIN__`.
7. Confirm `curl -f https://__DOMAIN__/health/`.

## Routine deploy

```bash
bash infrastructure/deployment/deploy.sh
```

This pulls code, installs deps, migrates, collects static, runs
`manage.py check --deploy`, restarts `cloud-idps`, and verifies `/health/`.

## Rollback

1. Identify the last good commit: `git log --oneline -10`.
2. `cd /srv/cloud-idps && git checkout <good-sha>` (or `git reset --hard <sha>`
   on the deploy checkout if no local changes).
3. Re-run `deploy.sh` to reinstall deps, re-migrate if needed, and restart.
4. If a migration must be undone, roll back explicitly:
   `.venv/bin/python manage.py migrate <app> <previous_migration>` before
   restarting. Confirm `/health/` returns 200.

## Backups

`backup_db.sh` runs `pg_dump | gzip`, uploads to `s3://__BUCKET__/backups/`
using the EC2 instance role (no stored keys), and keeps local copies for
7 days. Schedule it with cron or a systemd timer.
