#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Run a Django management command on the EC2 host with the production
# environment loaded, as the unprivileged app user.
#
#   bash infrastructure/deployment/manage.sh createsuperuser
#   bash infrastructure/deployment/manage.sh migrate --noinput
#   bash infrastructure/deployment/manage.sh shell
#
# Why: the env file (/etc/cloud-idps/cloud-idps.env) is readable only by root
# and the idps group, and with DEBUG=False Django refuses to start without
# SECRET_KEY. Running manage.py directly as the deploy user would crash.
# ---------------------------------------------------------------------------
set -euo pipefail

APP_DIR="${APP_DIR:-/srv/cloud-idps}"
APP_USER="${APP_USER:-idps}"
ENV_FILE="${ENV_FILE:-/etc/cloud-idps/cloud-idps.env}"

if [[ $# -eq 0 ]]; then
    echo "Usage: $0 <manage.py command> [args...]" >&2
    exit 2
fi

# shellcheck disable=SC2016  # $0/$@ are expanded by the inner bash, on purpose.
exec sudo -u "${APP_USER}" -- bash -c '
    set -euo pipefail
    set -a; source "$0"; set +a
    cd "$1"; shift
    exec .venv/bin/python manage.py "$@"
' "${ENV_FILE}" "${APP_DIR}" "$@"
