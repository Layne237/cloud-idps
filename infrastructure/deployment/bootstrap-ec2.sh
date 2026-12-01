#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Cloud IDPS - one-shot, idempotent EC2 bootstrap (Ubuntu 24.04)
# ---------------------------------------------------------------------------
# Takes a fresh (or partly configured) Ubuntu 24.04 instance to:
#   PostgreSQL 16 on localhost -> Gunicorn/Django (systemd) on 127.0.0.1:8000
#   -> Nginx -> HTTPS (Let's Encrypt, auto-renew) -> GET /health/ = 200
# Re-running is safe: every step checks what already exists and skips it.
# Existing secrets (SECRET_KEY, DB password) are never regenerated.
#
# Prerequisites
#   * Security group: 80 + 443 open to the internet, 22 only from your IP.
#   * A DNS name pointing to the instance's public IP (e.g. a free DuckDNS
#     subdomain). Let's Encrypt cannot issue for a bare EC2 hostname.
#   * The repository checked out at /srv/cloud-idps by the deploy user, OR
#     REPO_URL set and a read-only GitHub deploy key for the deploy user.
#
# Usage (from the instance, as the ubuntu user):
#   sudo DOMAIN=cloud-idps.duckdns.org CERTBOT_EMAIL=you@example.com \
#        ADMIN_IP=203.0.113.10 \
#        bash /srv/cloud-idps/infrastructure/deployment/bootstrap-ec2.sh
#
# Optional variables
#   REPO_URL      git@github.com:Layne237/cloud-idps.git (used only if no checkout)
#   BRANCH        main
#   APP_DIR       /srv/cloud-idps
#   DEPLOY_USER   ubuntu  (owns the code; runs git pull / deploy.sh)
#   APP_USER      idps    (runs Gunicorn; can read code, cannot modify it)
#   ADMIN_IP      your public IP; added to the IDPS allowlist so the team
#                 can never block itself
#   HTTP_ONLY=1   skip TLS (smoke test only: login will not work over HTTP
#                 because cookies are Secure when DEBUG=False)
#   SKIP_UPGRADE=1  skip apt-get upgrade
# ---------------------------------------------------------------------------
set -Eeuo pipefail
trap 'echo "ERROR at line ${LINENO}. Fix the cause and re-run; the script is idempotent." >&2' ERR

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '\033[1;33mWARNING: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

# ----------------------------------------------------------------- inputs --
APP_DIR="${APP_DIR:-/srv/cloud-idps}"
APP_USER="${APP_USER:-idps}"
DEPLOY_USER="${DEPLOY_USER:-ubuntu}"
BRANCH="${BRANCH:-main}"
REPO_URL="${REPO_URL:-}"
DOMAIN="${DOMAIN:-}"
CERTBOT_EMAIL="${CERTBOT_EMAIL:-}"
ADMIN_IP="${ADMIN_IP:-}"
HTTP_ONLY="${HTTP_ONLY:-0}"
SKIP_UPGRADE="${SKIP_UPGRADE:-0}"

DB_NAME="cloud_idps"
DB_USER="idps"
ENV_DIR="/etc/cloud-idps"
ENV_FILE="${ENV_DIR}/cloud-idps.env"
SERVICE="cloud-idps"
REPO_INFRA="${APP_DIR}/infrastructure"

[[ ${EUID} -eq 0 ]] || die "run with sudo."
# shellcheck disable=SC1091
source /etc/os-release
[[ "${ID:-}" == "ubuntu" && "${VERSION_ID:-}" == "24.04" ]] \
    || die "Ubuntu 24.04 only (found ${PRETTY_NAME:-unknown})."
[[ -n "${DOMAIN}" ]] || die "set DOMAIN (DNS name of this instance; an IP is accepted only with HTTP_ONLY=1)."
if [[ "${HTTP_ONLY}" != "1" ]]; then
    [[ -n "${CERTBOT_EMAIL}" ]] || die "set CERTBOT_EMAIL (Let's Encrypt expiry notices)."
fi
id "${DEPLOY_USER}" >/dev/null 2>&1 || die "deploy user '${DEPLOY_USER}' does not exist."
if [[ -n "${ADMIN_IP}" ]]; then
    python3 -c 'import ipaddress,sys; ipaddress.ip_address(sys.argv[1])' "${ADMIN_IP}" \
        || die "ADMIN_IP '${ADMIN_IP}' is not a valid IP address."
fi

as_deploy() { sudo -u "${DEPLOY_USER}" -H -- "$@"; }
cd /   # avoid "could not change directory" noise when switching users

# ----------------------------------------------------------- 1. packages --
log "1/9 System packages"
# Small instances (t3.micro ~950 MB, t3.small ~1905 MB usable) can OOM during
# apt upgrade, pip install or with PostgreSQL + Gunicorn + CloudWatch agent
# running together. 2048 MB covers both; "2 GiB" instances report < 2048.
mem_mb="$(awk '/^MemTotal:/ {print int($2/1024)}' /proc/meminfo)"
active_swap="$(swapon --noheadings --show=NAME,SIZE | tr '\n' ' ' | sed 's/ *$//')"
if [[ "${mem_mb}" -lt 2048 && -z "${active_swap}" ]]; then
    if [[ ! -f /swapfile ]]; then
        fallocate -l 2G /swapfile 2>/dev/null || dd if=/dev/zero of=/swapfile bs=1M count=2048 status=none
    fi
    chmod 600 /swapfile
    swapon /swapfile 2>/dev/null || { mkswap /swapfile >/dev/null; swapon /swapfile; }
    info "RAM ${mem_mb} MB and no swap: enabled 2 GB /swapfile"
elif [[ -n "${active_swap}" ]]; then
    info "RAM ${mem_mb} MB, swap already active: ${active_swap}"
else
    info "RAM ${mem_mb} MB (>= 2048 MB), no swap needed"
fi
if [[ -f /swapfile ]]; then
    grep -q '^/swapfile[[:space:]]' /etc/fstab || { echo '/swapfile none swap sw 0 0' >> /etc/fstab; info "added /swapfile to /etc/fstab"; }
    if [[ "$(cat /etc/sysctl.d/99-cloud-idps.conf 2>/dev/null)" != "vm.swappiness=10" ]]; then
        echo 'vm.swappiness=10' > /etc/sysctl.d/99-cloud-idps.conf
        sysctl -q -p /etc/sysctl.d/99-cloud-idps.conf
        info "vm.swappiness=10 (/etc/sysctl.d/99-cloud-idps.conf)"
    fi
fi
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
apt-get update -qq
if [[ "${SKIP_UPGRADE}" != "1" ]]; then
    apt-get upgrade -y -qq
fi
apt-get install -y -qq \
    nginx postgresql postgresql-client \
    python3.12 python3.12-venv python3-pip \
    git curl ca-certificates certbot logrotate unattended-upgrades >/dev/null
if ! command -v aws >/dev/null 2>&1; then
    info "Installing AWS CLI v2 (snap) for S3 backups"
    snap install aws-cli --classic >/dev/null
fi
info "python3.12 $(python3.12 -c 'import platform; print(platform.python_version())'), $(psql --version | head -1)"
[[ -f /var/run/reboot-required ]] && warn "a reboot is pending after upgrades; schedule 'sudo reboot' when convenient."

# --------------------------------------------------------------- 2. users --
log "2/9 Service account"
if id "${APP_USER}" >/dev/null 2>&1; then
    info "user ${APP_USER} exists"
else
    useradd --system --home-dir /nonexistent --no-create-home \
        --shell /usr/sbin/nologin "${APP_USER}"
    info "created system user ${APP_USER}"
fi

# ---------------------------------------------------------------- 3. code --
log "3/9 Application code at ${APP_DIR}"
if [[ ! -d "${APP_DIR}/.git" ]]; then
    [[ -n "${REPO_URL}" ]] || die "no checkout at ${APP_DIR}. Clone it first as ${DEPLOY_USER}, or set REPO_URL (needs a GitHub deploy key, see docs/deployment.md)."
    if [[ -d "${APP_DIR}" && -n "$(ls -A "${APP_DIR}")" ]]; then
        die "${APP_DIR} exists, is not empty and is not a git checkout. Move it aside first."
    fi
    install -d -o "${DEPLOY_USER}" -g "${APP_USER}" -m 0750 "${APP_DIR}"
    as_deploy git clone --branch "${BRANCH}" "${REPO_URL}" "${APP_DIR}"
fi
# Code: deploy user owns it, app user (group) can read it, others cannot.
# staticfiles/ is excluded: it belongs to the app user and is public via Nginx.
find "${APP_DIR}" -path "${APP_DIR}/staticfiles" -prune -o \
    -exec chown "${DEPLOY_USER}:${APP_USER}" {} + -exec chmod g+rX,g-w,o-rwx {} +
# setgid on directories: files created by later `git pull`s keep group idps.
find "${APP_DIR}" -path "${APP_DIR}/staticfiles" -prune -o -type d -exec chmod g+s {} +
# Nginx (www-data) must traverse into staticfiles/ without listing the code.
chmod o+x "${APP_DIR}"
install -d -o "${APP_USER}" -g "${APP_USER}" -m 0755 "${APP_DIR}/staticfiles"
info "checkout $(as_deploy git -C "${APP_DIR}" rev-parse --abbrev-ref HEAD)@$(as_deploy git -C "${APP_DIR}" rev-parse --short HEAD), owned by ${DEPLOY_USER}:${APP_USER}"

# ---------------------------------------------------------- 4. PostgreSQL --
log "4/9 PostgreSQL (localhost only)"
systemctl enable --now postgresql >/dev/null
listen="$(sudo -u postgres psql -tAc 'SHOW listen_addresses')"
if [[ "${listen}" != "localhost" ]]; then
    warn "listen_addresses was '${listen}'; forcing 'localhost'"
    sudo -u postgres psql -qc "ALTER SYSTEM SET listen_addresses = 'localhost'"
    systemctl restart postgresql
fi

# Reuse the existing DB password if the env file already has one.
db_pass=""
if [[ -f "${ENV_FILE}" ]]; then
    db_pass="$(sed -n -E 's#^DATABASE_URL=postgres(ql)?://[^:]*:([^@]*)@.*#\2#p' "${ENV_FILE}")"
fi
if [[ -z "${db_pass}" ]]; then
    db_pass="$(python3 -c 'import secrets; print(secrets.token_hex(24))')"
fi
# The password goes through stdin, not argv, so it never shows in `ps`.
sudo -u postgres psql -q -v ON_ERROR_STOP=1 >/dev/null <<SQL
\set usr '${DB_USER}'
\set db '${DB_NAME}'
\set pw '${db_pass}'
SELECT format('CREATE ROLE %I LOGIN', :'usr')
 WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = :'usr') \gexec
SELECT format('ALTER ROLE %I WITH LOGIN PASSWORD %L', :'usr', :'pw') \gexec
SELECT format('CREATE DATABASE %I OWNER %I', :'db', :'usr')
 WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = :'db') \gexec
SELECT format('REVOKE ALL ON DATABASE %I FROM PUBLIC', :'db') \gexec
SQL
info "role '${DB_USER}' and database '${DB_NAME}' ready"

# ------------------------------------------------------------ 5. env file --
log "5/9 Environment file ${ENV_FILE}"
install -d -o root -g "${APP_USER}" -m 0750 "${ENV_DIR}"
allow_net="127.0.0.1/32"
allow_ips="127.0.0.1"
if [[ -n "${ADMIN_IP}" ]]; then
    allow_net="${allow_net},${ADMIN_IP}/32"
    allow_ips="${allow_ips},${ADMIN_IP}"
fi
if [[ "${HTTP_ONLY}" == "1" ]]; then scheme="http"; ssl_redirect="False"; else scheme="https"; ssl_redirect="True"; fi

# set_kv KEY VALUE: replace the line if present, append it otherwise.
set_kv() {
    if grep -q "^$1=" "${ENV_FILE}"; then
        sed -i "s|^$1=.*|$1=$2|" "${ENV_FILE}"
    else
        printf '%s=%s\n' "$1" "$2" >> "${ENV_FILE}"
    fi
}

if [[ -f "${ENV_FILE}" ]]; then
    info "exists; keeping SECRET_KEY, re-applying values derived from this run's inputs"
    grep -q '^SECRET_KEY=.\{40,\}' "${ENV_FILE}" \
        || set_kv SECRET_KEY "$(python3 -c 'import secrets; print(secrets.token_urlsafe(50))')"
    set_kv DEBUG False
    set_kv ALLOWED_HOSTS "${DOMAIN},127.0.0.1,localhost"
    set_kv CSRF_TRUSTED_ORIGINS "${scheme}://${DOMAIN}"
    set_kv DATABASE_URL "postgres://${DB_USER}:${db_pass}@127.0.0.1:5432/${DB_NAME}"
    set_kv SECURE_SSL_REDIRECT "${ssl_redirect}"
    set_kv IDPS_TRUSTED_PROXIES 127.0.0.1
    set_kv IDPS_CLIENT_IP_HEADER HTTP_X_REAL_IP
    set_kv IDPS_TRUST_XFF False
    if [[ -n "${ADMIN_IP}" ]] && ! grep -q "^IDPS_PREVENTION_ALLOWLIST=.*${ADMIN_IP}/32" "${ENV_FILE}"; then
        current="$(sed -n 's/^IDPS_PREVENTION_ALLOWLIST=//p' "${ENV_FILE}")"
        set_kv IDPS_PREVENTION_ALLOWLIST "${current:-127.0.0.1/32},${ADMIN_IP}/32"
        current="$(sed -n 's/^IDPS_ALLOWLIST_IPS=//p' "${ENV_FILE}")"
        set_kv IDPS_ALLOWLIST_IPS "${current:-127.0.0.1},${ADMIN_IP}"
        info "added ${ADMIN_IP} to the IDPS allowlist"
    fi
else
    secret_key="$(python3 -c 'import secrets; print(secrets.token_urlsafe(50))')"
    umask 027
    cat > "${ENV_FILE}" <<ENV
# Generated by bootstrap-ec2.sh on $(date -u +%Y-%m-%dT%H:%M:%SZ). NEVER commit this file.
# Edit with: sudoedit ${ENV_FILE}   then: sudo systemctl restart ${SERVICE}
SECRET_KEY=${secret_key}
DEBUG=False
ALLOWED_HOSTS=${DOMAIN},127.0.0.1,localhost
CSRF_TRUSTED_ORIGINS=${scheme}://${DOMAIN}
DATABASE_URL=postgres://${DB_USER}:${db_pass}@127.0.0.1:5432/${DB_NAME}
SECURE_SSL_REDIRECT=${ssl_redirect}
# Raise to 2592000 (30 days) once HTTPS has been stable for a few days.
SECURE_HSTS_SECONDS=3600

# Client IP: trust X-Real-IP only from Nginx on loopback. Keep XFF off on EC2.
IDPS_TRUSTED_PROXIES=127.0.0.1
IDPS_CLIENT_IP_HEADER=HTTP_X_REAL_IP
IDPS_TRUST_XFF=False
# Never auto-block these (team admin IP prevents self-lockout).
IDPS_PREVENTION_ALLOWLIST=${allow_net}
IDPS_ALLOWLIST_IPS=${allow_ips}

LOG_LEVEL=INFO
ENV
    umask 022
    info "created with a fresh SECRET_KEY"
fi
chown root:"${APP_USER}" "${ENV_FILE}"
chmod 0640 "${ENV_FILE}"

# ------------------------------------------------------- 6. Python + app --
log "6/9 Virtualenv, dependencies, migrations, static files"
if [[ ! -x "${APP_DIR}/.venv/bin/python" ]]; then
    as_deploy python3.12 -m venv "${APP_DIR}/.venv"
fi
as_deploy "${APP_DIR}/.venv/bin/pip" install --quiet --disable-pip-version-check -r "${APP_DIR}/requirements.txt"
chmod -R g+rX,o-rwx "${APP_DIR}/.venv"
MANAGE="${REPO_INFRA}/deployment/manage.sh"
bash "${MANAGE}" migrate --noinput
bash "${MANAGE}" collectstatic --noinput --verbosity 0
bash "${MANAGE}" check --deploy

# ------------------------------------------------------ 7. systemd + logs --
log "7/9 systemd service + log rotation"
if ! systemctl is-active --quiet "${SERVICE}" && ss -tlnH 'sport = :8000' | grep -q .; then
    die "port 8000 is already used by another process (an older Gunicorn service?):
$(ss -tlnpH 'sport = :8000')
Stop and disable it (e.g. sudo systemctl disable --now <old-service>), then re-run."
fi
install -m 0644 "${REPO_INFRA}/systemd/cloud-idps.service" /etc/systemd/system/cloud-idps.service
install -m 0644 "${REPO_INFRA}/logrotate/cloud-idps" /etc/logrotate.d/cloud-idps
systemctl daemon-reload
systemctl enable "${SERVICE}" >/dev/null
systemctl restart "${SERVICE}"
for attempt in $(seq 1 10); do
    if curl -fsS --max-time 3 http://127.0.0.1:8000/health/ >/dev/null 2>&1; then
        info "Gunicorn healthy on 127.0.0.1:8000 (attempt ${attempt})"
        break
    fi
    [[ ${attempt} -eq 10 ]] && die "Gunicorn did not become healthy. See: tail -n 50 /var/log/cloud-idps/app.log"
    sleep 2
done
# Deploy user may restart the service without a password (used by deploy.sh).
cat > /etc/sudoers.d/cloud-idps-deploy <<SUDO
${DEPLOY_USER} ALL=(root) NOPASSWD: /usr/bin/systemctl restart ${SERVICE}, /usr/bin/systemctl reload ${SERVICE}, /usr/bin/systemctl status ${SERVICE}
${DEPLOY_USER} ALL=(${APP_USER}) NOPASSWD: ALL
SUDO
chmod 0440 /etc/sudoers.d/cloud-idps-deploy
visudo -cf /etc/sudoers.d/cloud-idps-deploy >/dev/null

# ----------------------------------------------------- 8. Nginx + HTTPS --
log "8/9 Nginx and TLS for ${DOMAIN}"
install -d -m 0755 /var/www/certbot
rm -f /etc/nginx/sites-enabled/default
others="$(find /etc/nginx/sites-enabled -mindepth 1 ! -name cloud-idps -printf '%f ' 2>/dev/null)"
[[ -n "${others}" ]] && warn "other enabled Nginx sites may intercept ${DOMAIN}: ${others}(remove them from /etc/nginx/sites-enabled/ if they are old attempts)"
render() { sed "s/__DOMAIN__/${DOMAIN}/g" "$1" > /etc/nginx/sites-available/cloud-idps; }
cert="/etc/letsencrypt/live/${DOMAIN}/fullchain.pem"

if [[ "${HTTP_ONLY}" != "1" && ! -f "${cert}" ]]; then
    # Preflight: DNS must point at this instance or certbot will fail.
    token="$(curl -fsS -X PUT -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' http://169.254.169.254/latest/api/token || true)"
    public_ip="$(curl -fsS -H "X-aws-ec2-metadata-token: ${token}" http://169.254.169.254/latest/meta-data/public-ipv4 || true)"
    resolved="$(getent ahostsv4 "${DOMAIN}" | awk 'NR==1{print $1}')"
    if [[ -n "${public_ip}" && "${resolved}" != "${public_ip}" ]]; then
        die "${DOMAIN} resolves to '${resolved:-nothing}', but this instance's public IP is ${public_ip}. Update the DNS record, wait a minute, then re-run."
    fi
fi

if [[ "${HTTP_ONLY}" == "1" || ! -f "${cert}" ]]; then
    render "${REPO_INFRA}/nginx/cloud-idps-http-only.conf"
    ln -sf /etc/nginx/sites-available/cloud-idps /etc/nginx/sites-enabled/cloud-idps
    nginx -t -q
    systemctl reload nginx
fi

if [[ "${HTTP_ONLY}" != "1" ]]; then
    if [[ ! -f "${cert}" ]]; then
        info "requesting certificate from Let's Encrypt"
        certbot certonly --webroot -w /var/www/certbot -d "${DOMAIN}" \
            --email "${CERTBOT_EMAIL}" --agree-tos --no-eff-email --non-interactive
    else
        info "certificate already present (auto-renewed by certbot.timer)"
    fi
    install -d -m 0755 /etc/letsencrypt/renewal-hooks/deploy
    printf '#!/bin/sh\nsystemctl reload nginx\n' > /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
    chmod 0755 /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
    render "${REPO_INFRA}/nginx/cloud-idps.conf"
    ln -sf /etc/nginx/sites-available/cloud-idps /etc/nginx/sites-enabled/cloud-idps
    nginx -t -q
    systemctl reload nginx
fi
systemctl enable --now unattended-upgrades >/dev/null 2>&1 || true

# ------------------------------------------------------------ 9. verify --
log "9/9 Verification"
public_url="${scheme}://${DOMAIN}/health/"
if body="$(curl -fsS --max-time 10 "${public_url}")"; then
    info "${public_url} -> ${body}"
else
    warn "${public_url} did not answer. Check the security group allows 80/443 and DNS."
fi
info "Listening sockets (8000 and 5432 must be on 127.0.0.1 only):"
ss -tlnH '( sport = :8000 or sport = :5432 or sport = :80 or sport = :443 )' \
    | awk '{printf "      %s\n", $4}'

cat <<NEXT

Bootstrap complete.

Next steps:
  1. Create the admin account:
       bash ${REPO_INFRA}/deployment/manage.sh createsuperuser
  2. Daily S3 backups (after the bucket exists):
       sudo BACKUP_BUCKET=<bucket> bash ${REPO_INFRA}/deployment/install-backup-timer.sh
  3. CloudWatch agent (after the instance role is attached):
       sudo bash ${REPO_INFRA}/aws/install-cloudwatch-agent.sh
  4. Future deploys:  cd ${APP_DIR} && bash infrastructure/deployment/deploy.sh
  5. Evidence for T-12/T-13/T-14: bash ${REPO_INFRA}/deployment/verify-deployment.sh
NEXT
