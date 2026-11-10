#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Cloud IDPS - application deploy step (run on the EC2 host)
# ---------------------------------------------------------------------------
# Pulls the latest code, installs pinned dependencies, migrates, collects
# static files, runs Django's deployment checks, restarts the service, and
# verifies /health/. Idempotent and safe to re-run. Review before first use.
#
# Usage (as the deploy user, which must be able to `sudo systemctl`):
#   bash infrastructure/deployment/deploy.sh
# Override defaults with APP_DIR / SERVICE / HEALTH_URL if your layout differs.
# ---------------------------------------------------------------------------
set -euo pipefail

APP_DIR="${APP_DIR:-/srv/cloud-idps}"
VENV_DIR="${VENV_DIR:-${APP_DIR}/.venv}"
SERVICE="${SERVICE:-cloud-idps}"
HEALTH_URL="${HEALTH_URL:-http://127.0.0.1:8000/health/}"

cd "${APP_DIR}"

echo "==> Pulling latest code (fast-forward only)"
git pull --ff-only

echo "==> Installing pinned dependencies"
"${VENV_DIR}/bin/pip" install -r requirements.txt

echo "==> Applying database migrations"
"${VENV_DIR}/bin/python" manage.py migrate --noinput

echo "==> Collecting static files"
"${VENV_DIR}/bin/python" manage.py collectstatic --noinput

echo "==> Running Django deployment checks"
"${VENV_DIR}/bin/python" manage.py check --deploy

echo "==> Restarting ${SERVICE}"
sudo systemctl restart "${SERVICE}"

echo "==> Verifying health endpoint: ${HEALTH_URL}"
for attempt in 1 2 3 4 5; do
    if curl --fail --silent --show-error --max-time 5 "${HEALTH_URL}" >/dev/null; then
        echo "Health check passed on attempt ${attempt}."
        echo "Deployment complete."
        exit 0
    fi
    echo "Health check not ready (attempt ${attempt}); retrying in 3s..."
    sleep 3
done

echo "ERROR: health check failed after restart. Check: journalctl -u ${SERVICE} -n 50" >&2
exit 1
