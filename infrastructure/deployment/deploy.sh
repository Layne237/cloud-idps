#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Cloud IDPS - routine deploy (run on the EC2 host as the deploy user)
# ---------------------------------------------------------------------------
# Pulls the latest code from main, installs pinned dependencies, migrates,
# collects static files, runs Django's deployment checks, restarts the
# service and verifies /health/. Idempotent and safe to re-run.
#
#   cd /srv/cloud-idps && bash infrastructure/deployment/deploy.sh
#
# First-time setup is done by bootstrap-ec2.sh, not by this script.
# Override with APP_DIR / BRANCH / SERVICE / HEALTH_URL if needed.
# Rollback: git checkout <good-sha> && SKIP_PULL=1 bash .../deploy.sh
# ---------------------------------------------------------------------------
set -euo pipefail

APP_DIR="${APP_DIR:-/srv/cloud-idps}"
VENV_DIR="${VENV_DIR:-${APP_DIR}/.venv}"
BRANCH="${BRANCH:-main}"
SERVICE="${SERVICE:-cloud-idps}"
HEALTH_URL="${HEALTH_URL:-http://127.0.0.1:8000/health/}"
MANAGE="${APP_DIR}/infrastructure/deployment/manage.sh"

cd "${APP_DIR}"

previous_sha="$(git rev-parse --short HEAD)"
echo "==> Current commit: ${previous_sha}"

if [[ "${SKIP_PULL:-0}" == "1" ]]; then
    echo "==> SKIP_PULL=1: deploying the commit already checked out (rollback mode)"
else
    echo "==> Pulling ${BRANCH} (fast-forward only)"
    git fetch --quiet origin "${BRANCH}"
    git checkout --quiet "${BRANCH}"
    git pull --ff-only --quiet origin "${BRANCH}"
fi
new_sha="$(git rev-parse --short HEAD)"
echo "    now at ${new_sha}"

echo "==> Installing pinned dependencies"
"${VENV_DIR}/bin/pip" install --quiet --disable-pip-version-check -r requirements.txt

echo "==> Applying database migrations"
bash "${MANAGE}" migrate --noinput

echo "==> Collecting static files"
bash "${MANAGE}" collectstatic --noinput --verbosity 0

echo "==> Running Django deployment checks"
bash "${MANAGE}" check --deploy

echo "==> Restarting ${SERVICE}"
sudo systemctl restart "${SERVICE}"

echo "==> Verifying health endpoint: ${HEALTH_URL}"
for attempt in 1 2 3 4 5; do
    if body="$(curl --fail --silent --show-error --max-time 5 "${HEALTH_URL}")" \
        && [[ "${body}" == *'"status": "ok"'* ]]; then
        echo "Health check passed on attempt ${attempt}: ${body}"
        echo "Deployment complete: ${previous_sha} -> ${new_sha}"
        exit 0
    fi
    echo "Health check not ready (attempt ${attempt}); retrying in 3s..."
    sleep 3
done

echo "ERROR: health check failed after restart." >&2
echo "Check: tail -n 50 /var/log/cloud-idps/app.log  and  journalctl -u ${SERVICE} -n 50" >&2
echo "Roll back with: git checkout ${previous_sha} && SKIP_PULL=1 bash ${APP_DIR}/infrastructure/deployment/deploy.sh" >&2
exit 1
