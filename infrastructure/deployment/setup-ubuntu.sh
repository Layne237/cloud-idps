#!/usr/bin/env bash
set -Eeuo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "ERROR: run this script with sudo on the Ubuntu EC2 host." >&2
  exit 1
fi

if [[ -z "${PROJECT_DIR:-}" || -z "${PROJECT_OWNER:-}" ]]; then
  echo "ERROR: set PROJECT_DIR (absolute path) and PROJECT_OWNER (existing non-root Linux user)." >&2
  echo "Example: sudo env PROJECT_DIR=/srv/project PROJECT_OWNER=deploy bash setup-ubuntu.sh" >&2
  exit 1
fi

if [[ "${PROJECT_DIR}" != /* || "${PROJECT_DIR}" == "/" ]]; then
  echo "ERROR: PROJECT_DIR must be an absolute path other than /." >&2
  exit 1
fi

if [[ "${PROJECT_OWNER}" == "root" ]] || ! id "${PROJECT_OWNER}" >/dev/null 2>&1; then
  echo "ERROR: PROJECT_OWNER must name an existing non-root Linux user." >&2
  exit 1
fi

if [[ ! -r /etc/os-release ]]; then
  echo "ERROR: cannot identify the operating system (/etc/os-release is missing)." >&2
  exit 1
fi

# shellcheck disable=SC1091
source /etc/os-release
if [[ "${ID:-}" != "ubuntu" || "${VERSION_ID:-}" != "24.04" ]]; then
  echo "ERROR: this script supports Ubuntu 24.04 only; found ${PRETTY_NAME:-unknown}." >&2
  exit 1
fi

echo "Updating Ubuntu 24.04 packages. This can take several minutes."
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get upgrade -y

echo "Installing host dependencies."
apt-get install -y \
  build-essential \
  ca-certificates \
  curl \
  git \
  nginx \
  pkg-config \
  python3 \
  python3-pip \
  python3-venv

if ! command -v python3.12 >/dev/null 2>&1; then
  echo "WARNING: python3.12 is not on PATH. The Python setup script will report its fallback interpreter." >&2
else
  python3.12 --version
fi

project_group="$(id -gn "${PROJECT_OWNER}")"
install -d -m 0750 -o "${PROJECT_OWNER}" -g "${project_group}" -- "${PROJECT_DIR}"

echo "Host preparation complete. Project directory: ${PROJECT_DIR}"
echo "Database-specific development packages were not installed; add only after the backend database is confirmed."
echo "No reboot was performed. Review package output and schedule a reboot if required."
echo "Nginx is installed but no site configuration was activated."
