# Deployment templates

These scripts are intended for a reviewed Ubuntu 24.04 EC2 host, not a
Codespace. They do not create AWS resources and have not been run against an
EC2 instance.

## Before running

Confirm with the backend owner:

- Django package/settings/WSGI module and supported Python version.
- The exact application directory and dependency file path.
- Database setup, migrations, static assets, environment variables, and
  service-account ownership.
- Nginx domain/IP, Gunicorn bind port, TLS certificate/termination, service
  name, and release/rollback steps.

The scripts require explicit paths and do not assume an application package
name or requirements-file location. They do not configure Django, create a
systemd service, run migrations, or configure TLS.

## Host preparation

From an SSH/Session Manager shell **on the EC2 host**, after reviewing the
script:

```bash
sudo env PROJECT_DIR=/srv/REPLACE_WITH_PROJECT_DIR \
  PROJECT_OWNER=REPLACE_WITH_LINUX_USER \
  bash infrastructure/deployment/setup-ubuntu.sh
```

This updates packages, installs host dependencies including Nginx, and creates
the explicitly selected project directory. It does not start or configure a
site. Database-specific development headers are omitted until the backend
database is confirmed. The update/upgrade operation changes the host and may
require a planned reboot; the script does not reboot automatically.

After placing or checking out the reviewed application code on EC2, prepare a
virtual environment:

```bash
PROJECT_DIR=/srv/REPLACE_WITH_PROJECT_DIR \
  bash infrastructure/deployment/setup-python.sh
```

To install dependencies, provide the backend owner's confirmed dependency-file
path. It must be an existing path, absolute or relative to `PROJECT_DIR`:

```bash
PROJECT_DIR=/srv/REPLACE_WITH_PROJECT_DIR \
REQUIREMENTS_FILE=REPLACE_WITH_CONFIRMED_REQUIREMENTS_PATH \
  bash infrastructure/deployment/setup-python.sh
```

If `REQUIREMENTS_FILE` is omitted, the script creates the virtual environment
and explicitly skips dependency installation. Python 3.12 is selected if
available; otherwise the installed `python3` is reported as a fallback. Agree
on the application's supported version and verify dependency compatibility
before treating 3.12 as mandatory.

## Application deployment

The application layout is now fixed (see
[deployment_notes.md](deployment_notes.md) for the full deployment contract).
`deploy.sh` pulls the latest code, installs pinned dependencies, runs
migrations, collects static files, runs `manage.py check --deploy`, restarts
the `cloud-idps` service, and verifies `/health/`:

```bash
# Run as the deploy user on the EC2 host (must be able to sudo systemctl):
bash infrastructure/deployment/deploy.sh
```

Defaults target `/srv/cloud-idps` with the `cloud-idps` systemd service; override
with `APP_DIR`, `VENV_DIR`, `SERVICE`, or `HEALTH_URL` if your layout differs.
The systemd unit is provided at
[../systemd/cloud-idps.service](../systemd/cloud-idps.service); its secrets are
injected from `/etc/cloud-idps/cloud-idps.env` (not from the repository).

## Database backups

[backup_db.sh](backup_db.sh) dumps PostgreSQL, compresses it, uploads it to
`s3://__BUCKET__/backups/` using the EC2 instance role (no stored keys), and
prunes local copies older than 7 days. Schedule it with cron or a systemd timer.

## Nginx

Review [the example configuration](../nginx/cloud-idps.conf.example), replace
all placeholders, validate it with `sudo nginx -t`, and only then install it
through the team's reviewed change process. This repository does not activate
the configuration or install Nginx in Codespaces. Configure and verify HTTPS
before serving real users.
