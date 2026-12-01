# Deployment contract

Fixed values every member can rely on. The step-by-step runbook is
[docs/deployment.md](../../docs/deployment.md).

## Deployment contract (fixed values)

| Item | Value |
|------|-------|
| Python | 3.12 |
| Django settings module | `config.settings` |
| WSGI application | `config.wsgi` |
| App directory | `/srv/cloud-idps` |
| Virtualenv | `/srv/cloud-idps/.venv` |
| Service user / group | `idps` / `idps` (reads code, cannot modify it) |
| Code owner (deploy user) | `ubuntu` |
| systemd service | `cloud-idps` |
| Env file (secrets) | `/etc/cloud-idps/cloud-idps.env` (root:idps, 0640) |
| Gunicorn bind | `127.0.0.1:8000` (loopback only) |
| Gunicorn workers | 3 |
| Health endpoint | `GET /health/` -> 200 `{"status":"ok",...}` |
| Static root | `/srv/cloud-idps/staticfiles` (served by Nginx at `/static/`) |
| Database | PostgreSQL 16 (`DATABASE_URL`) |
| App logs | `/var/log/cloud-idps/` (`app.log`, `gunicorn-access.log`, `gunicorn-error.log`, `backup.log`) |
| Nginx logs | `/var/log/nginx/cloud-idps.{access,error}.log` |
| Client IP header | `X-Real-IP`, set by Nginx, trusted from `127.0.0.1` only |
| Backups | daily 02:30 UTC → `s3://$BUCKET/backups/` (timer `cloud-idps-backup`) |
| Region | eu-west-1 |

## Required environment variables

Set these in `/etc/cloud-idps/cloud-idps.env` (see `.env.example` for the full
list and placeholder values). At minimum for production:

```
SECRET_KEY=<50+ random chars, generated on the host, never committed>
DEBUG=False
ALLOWED_HOSTS=__DOMAIN__,127.0.0.1,localhost   # loopback needed for health checks
CSRF_TRUSTED_ORIGINS=https://__DOMAIN__
DATABASE_URL=postgres://idps:__DB_PASSWORD__@127.0.0.1:5432/cloud_idps
SECURE_SSL_REDIRECT=True
SECURE_HSTS_SECONDS=3600            # raise to 2592000 once HTTPS is stable
IDPS_TRUSTED_PROXIES=127.0.0.1
IDPS_CLIENT_IP_HEADER=HTTP_X_REAL_IP
IDPS_TRUST_XFF=False
IDPS_PREVENTION_ALLOWLIST=127.0.0.1/32,__ADMIN_IP__/32
```

`bootstrap-ec2.sh` generates this file with a fresh `SECRET_KEY` and DB
password; you normally never write it by hand.

## Running management commands

Always through the wrapper (loads the env file, runs as `idps`):

```bash
bash /srv/cloud-idps/infrastructure/deployment/manage.sh <command>
```

Setup, deploy, rollback, backups and restore: see the
[runbook](../../docs/deployment.md).
