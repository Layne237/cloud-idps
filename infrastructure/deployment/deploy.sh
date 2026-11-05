#!/usr/bin/env bash
set -Eeuo pipefail

if [[ -z "${APP_DIR:-}" ]]; then
  echo "ERROR: APP_DIR is required; see infrastructure/deployment/README.md." >&2
  exit 1
fi
if [[ -z "${VENV_DIR:-}" ]]; then
  echo "ERROR: VENV_DIR is required; see infrastructure/deployment/README.md." >&2
  exit 1
fi
if [[ -z "${REQUIREMENTS_FILE:-}" ]]; then
  echo "ERROR: REQUIREMENTS_FILE is required; see infrastructure/deployment/README.md." >&2
  exit 1
fi
if [[ -z "${MANAGE_PY:-}" ]]; then
  echo "ERROR: MANAGE_PY is required; see infrastructure/deployment/README.md." >&2
  exit 1
fi
if [[ -z "${DJANGO_SETTINGS_MODULE:-}" ]]; then
  echo "ERROR: DJANGO_SETTINGS_MODULE is required; see infrastructure/deployment/README.md." >&2
  exit 1
fi
if [[ -z "${GUNICORN_SERVICE:-}" ]]; then
  echo "ERROR: GUNICORN_SERVICE is required; see infrastructure/deployment/README.md." >&2
  exit 1
fi

if [[ "${EUID}" -ne 0 ]]; then
  echo "ERROR: run this deployment step with sudo on the EC2 host." >&2
  exit 1
fi

if [[ "${APP_DIR}" != /* || ! -d "${APP_DIR}" ]]; then
  echo "ERROR: APP_DIR must be an existing absolute application directory." >&2
  exit 1
fi

if [[ "${VENV_DIR}" != /* || ! -x "${VENV_DIR}/bin/python" ]]; then
  echo "ERROR: VENV_DIR must be an absolute path to an existing Python virtual environment." >&2
  exit 1
fi

resolve_app_file() {
  local path="$1"
  if [[ "${path}" = /* ]]; then
    printf '%s\n' "${path}"
  else
    printf '%s/%s\n' "${APP_DIR}" "${path}"
  fi
}

requirements_path="$(resolve_app_file "${REQUIREMENTS_FILE}")"
manage_path="$(resolve_app_file "${MANAGE_PY}")"

if [[ ! -f "${requirements_path}" ]]; then
  echo "ERROR: dependency file not found: ${requirements_path}" >&2
  exit 1
fi
if [[ ! -f "${manage_path}" ]]; then
  echo "ERROR: Django manage.py not found: ${manage_path}" >&2
  exit 1
fi
if [[ ! "${GUNICORN_SERVICE}" =~ ^[A-Za-z0-9_.@:-]+(\.service)?$ ]]; then
  echo "ERROR: GUNICORN_SERVICE contains unsupported characters." >&2
  exit 1
fi

if ! systemctl cat "${GUNICORN_SERVICE}" >/dev/null 2>&1; then
  echo "ERROR: systemd service does not exist: ${GUNICORN_SERVICE}" >&2
  echo "Create and review the service definition before deploying." >&2
  exit 1
fi

echo "Installing the explicitly selected application dependencies."
"${VENV_DIR}/bin/python" -m pip install --requirement "${requirements_path}"

echo "Running Django deployment checks."
(
  cd "${APP_DIR}"
  DJANGO_SETTINGS_MODULE="${DJANGO_SETTINGS_MODULE}" \
    "${VENV_DIR}/bin/python" "${manage_path}" check --deploy
)

echo "Restarting the existing service: ${GUNICORN_SERVICE}"
systemctl restart "${GUNICORN_SERVICE}"
systemctl --no-pager --full status "${GUNICORN_SERVICE}"
echo "Deployment step complete. Migrations and code checkout are intentionally not performed."
