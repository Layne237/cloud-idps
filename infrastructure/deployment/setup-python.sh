#!/usr/bin/env bash
set -Eeuo pipefail

if [[ -z "${PROJECT_DIR:-}" ]]; then
  echo "ERROR: set PROJECT_DIR to the application checkout directory." >&2
  echo "Example: PROJECT_DIR=/srv/project bash setup-python.sh" >&2
  exit 1
fi

if [[ "${PROJECT_DIR}" != /* || "${PROJECT_DIR}" == "/" ]]; then
  echo "ERROR: PROJECT_DIR must be an absolute path other than /." >&2
  exit 1
fi

if [[ ! -d "${PROJECT_DIR}" ]]; then
  echo "Creating project directory: ${PROJECT_DIR}"
  mkdir -p -- "${PROJECT_DIR}"
fi

if [[ -n "${VENV_DIR:-}" ]]; then
  if [[ "${VENV_DIR}" != /* || "${VENV_DIR}" == "/" ]]; then
    echo "ERROR: VENV_DIR must be an absolute path other than /." >&2
    exit 1
  fi
else
  VENV_DIR="${PROJECT_DIR}/.venv"
fi

if command -v python3.12 >/dev/null 2>&1; then
  python_bin="$(command -v python3.12)"
  echo "Using Python 3.12 (the provisional deployment target)."
elif command -v python3 >/dev/null 2>&1; then
  python_bin="$(command -v python3)"
  echo "WARNING: Python 3.12 was not found; falling back to ${python_bin}." >&2
  echo "Confirm the backend's supported Python version and dependency compatibility before deployment." >&2
else
  echo "ERROR: Python 3 is not installed. Run setup-ubuntu.sh on Ubuntu 24.04 first." >&2
  exit 1
fi

"${python_bin}" --version
"${python_bin}" -m venv "${VENV_DIR}"
echo "Virtual environment ready: ${VENV_DIR}"

if [[ -z "${REQUIREMENTS_FILE:-}" ]]; then
  echo "REQUIREMENTS_FILE was not provided; dependency installation skipped."
  echo "Ask the backend owner for the confirmed dependency-file path."
  exit 0
fi

if [[ "${REQUIREMENTS_FILE}" = /* ]]; then
  requirements_path="${REQUIREMENTS_FILE}"
else
  requirements_path="${PROJECT_DIR}/${REQUIREMENTS_FILE}"
fi

if [[ ! -f "${requirements_path}" ]]; then
  echo "ERROR: the specified dependency file does not exist: ${requirements_path}" >&2
  exit 1
fi

"${VENV_DIR}/bin/python" -m pip install --requirement "${requirements_path}"
echo "Dependencies installed from the explicitly provided file."
echo "Confirm application compatibility and run the project's tests before release."
