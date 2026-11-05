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

The `deploy.sh` template expects the application, virtual environment,
requirements file, Django settings module, WSGI module, and systemd service to
already be agreed and present. It installs the provided requirements, runs
`manage.py check --deploy`, then restarts the named service. It does not pull
code, run migrations, alter Nginx, or provision AWS. Review it and set every
required value explicitly:

```bash
sudo env \
  APP_DIR=/srv/REPLACE_WITH_APP_DIR \
  VENV_DIR=/srv/REPLACE_WITH_VENV_DIR \
  REQUIREMENTS_FILE=REPLACE_WITH_REQUIREMENTS_PATH \
  MANAGE_PY=REPLACE_WITH_MANAGE_PY_PATH \
  DJANGO_SETTINGS_MODULE=REPLACE_WITH_SETTINGS_MODULE \
  GUNICORN_SERVICE=REPLACE_WITH_SYSTEMD_SERVICE \
  bash infrastructure/deployment/deploy.sh
```

`MANAGE_PY` and `REQUIREMENTS_FILE` may be absolute or relative to `APP_DIR`.
The systemd service definition and its environment/secret injection are not
provided because the application layout and runtime settings are pending
confirmation.

## Nginx

Review [the example configuration](../nginx/cloud-idps.conf.example), replace
all placeholders, validate it with `sudo nginx -t`, and only then install it
through the team's reviewed change process. This repository does not activate
the configuration or install Nginx in Codespaces. Configure and verify HTTPS
before serving real users.
