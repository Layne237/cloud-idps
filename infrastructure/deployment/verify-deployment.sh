#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Cloud IDPS - deployment verification (Member 1 tests + security checklist)
# ---------------------------------------------------------------------------
# remote  Run from YOUR LAPTOP (outside AWS). Covers T-13 and HTTPS checks:
#           DOMAIN=cloud-idps.duckdns.org bash verify-deployment.sh remote
# host    Run ON THE EC2 HOST. Covers T-12, T-14 and the security checklist:
#           sudo bash /srv/cloud-idps/infrastructure/deployment/verify-deployment.sh host
#
# Save the output as evidence, e.g.:
#   ... | tee docs/evidence/verify-remote-$(date +%F).txt
# Secrets are only compared, never printed.
# ---------------------------------------------------------------------------
set -uo pipefail

pass=0; fail=0
PASS() { printf '  PASS  %s\n' "$*"; pass=$((pass+1)); }
FAIL() { printf '  FAIL  %s\n' "$*"; fail=$((fail+1)); }
INFO() { printf '  info  %s\n' "$*"; }
hdr()  { printf '\n[%s]\n' "$*"; }
summary() {
    printf '\nResult: %d passed, %d failed  (%s, %s)\n' "${pass}" "${fail}" "$1" "$(date -u +%FT%TZ)"
    [[ ${fail} -eq 0 ]]
}

port_open() {  # port_open host port -> 0 if a TCP connection succeeds within 4s
    timeout 4 bash -c ">/dev/tcp/$1/$2" 2>/dev/null
}

# check_secrets <env-file> <log-dir>... : T-14, compares real secret values
# (never printed) and generic secret patterns against the given log dirs.
check_secrets() {
    local env_file="$1"; shift
    local logs=("$@") leaked=0 s hits
    local patterns='password=[^&[:space:]]+|BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}|sessionid=[a-z0-9]{20,}|csrftoken=[A-Za-z0-9]{20,}'
    local secrets=()
    mapfile -t secrets < <(sed -n -e 's/^SECRET_KEY=//p' -e 's#^DATABASE_URL=postgres://[^:]*:\([^@]*\)@.*#\1#p' "${env_file}")
    [[ ${#secrets[@]} -ge 2 ]] || { FAIL "could not read SECRET_KEY and DB password from ${env_file}"; return; }
    for s in "${secrets[@]}"; do
        [[ ${#s} -lt 12 ]] && continue
        if grep -rqF -- "${s}" "${logs[@]}" 2>/dev/null \
            || journalctl -u cloud-idps --no-pager 2>/dev/null | grep -qF -- "${s}"; then
            leaked=1
        fi
    done
    [[ ${leaked} -eq 0 ]] && PASS "SECRET_KEY and DB password absent from logs and journal" \
        || FAIL "a secret value appears in the logs (search with grep -rF, do not paste it anywhere)"
    hits="$(grep -rlE -- "${patterns}" "${logs[@]}" 2>/dev/null | wc -l)"
    [[ "${hits}" -eq 0 ]] && PASS "no passwords, private keys, AWS keys or session tokens in logs" \
        || FAIL "${hits} log file(s) match secret patterns: grep -rlE '${patterns}' ${logs[*]}"
}

# =================================================================== remote
remote() {
    : "${DOMAIN:?set DOMAIN=your.domain}"
    echo "Cloud IDPS remote verification for ${DOMAIN}"

    hdr "HTTPS and redirects"
    body="$(curl -fsS --max-time 10 "https://${DOMAIN}/health/" 2>/dev/null)"
    [[ "${body}" == *'"status": "ok"'* ]] && PASS "GET https://${DOMAIN}/health/ -> ${body}" || FAIL "health over HTTPS (got: ${body:-no answer})"
    code="$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' --max-time 10 "http://${DOMAIN}/")"
    [[ "${code}" == 301\ https://* ]] && PASS "HTTP redirects to HTTPS (${code})" || FAIL "HTTP -> HTTPS redirect (got: ${code})"

    headers="$(curl -sSI --max-time 10 "https://${DOMAIN}/" 2>/dev/null | tr -d '\r')"
    for h in strict-transport-security x-content-type-options x-frame-options referrer-policy; do
        grep -qi "^${h}:" <<<"${headers}" && PASS "header ${h}" || FAIL "missing header ${h}"
    done
    grep -qi '^server: nginx$' <<<"${headers}" && PASS "server version hidden (server_tokens off)" \
        || INFO "server header: $(grep -i '^server:' <<<"${headers}" || echo none)"

    expiry="$(echo | openssl s_client -connect "${DOMAIN}:443" -servername "${DOMAIN}" 2>/dev/null \
        | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)"
    if [[ -n "${expiry}" ]]; then
        days=$(( ($(date -d "${expiry}" +%s) - $(date +%s)) / 86400 ))
        [[ ${days} -gt 7 ]] && PASS "TLS certificate valid, ${days} days left" || FAIL "TLS certificate expires in ${days} days"
    else
        FAIL "could not read TLS certificate"
    fi
    tls10="$(echo | openssl s_client -connect "${DOMAIN}:443" -servername "${DOMAIN}" -tls1_1 2>&1 | grep -c 'Cipher is (NONE)\|alert\|no protocols' || true)"
    [[ "${tls10}" -gt 0 ]] && PASS "TLS 1.1 refused" || INFO "TLS 1.1 check inconclusive (local OpenSSL may not offer it)"

    hdr "T-13 Ports from the internet (only 80/443 should answer)"
    for p in 80 443; do port_open "${DOMAIN}" "${p}" && PASS "port ${p} open" || FAIL "port ${p} closed"; done
    for p in 5432 8000 3306 6379; do port_open "${DOMAIN}" "${p}" && FAIL "port ${p} reachable from the internet" || PASS "port ${p} refused/filtered"; done
    if port_open "${DOMAIN}" 22; then
        INFO "port 22 answers from this network (OK only if this is your ADMIN_IP)"
    else
        PASS "port 22 not reachable from this network"
    fi

    hdr "Admin surface"
    code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "https://${DOMAIN}/idps/")"
    [[ "${code}" == "302" || "${code}" == "403" ]] && PASS "/idps/ requires login (${code})" || FAIL "/idps/ returned ${code}"
    summary "remote"
}

# ===================================================================== host
host() {
    [[ ${EUID} -eq 0 ]] || { echo "Run with sudo." >&2; exit 2; }
    APP_DIR="${APP_DIR:-/srv/cloud-idps}"
    ENV_FILE="/etc/cloud-idps/cloud-idps.env"
    MANAGE="${APP_DIR}/infrastructure/deployment/manage.sh"
    echo "Cloud IDPS host verification on $(hostname) ($(lsb_release -ds 2>/dev/null))"

    hdr "Services"
    for s in cloud-idps nginx postgresql certbot.timer cloud-idps-backup.timer amazon-cloudwatch-agent unattended-upgrades; do
        systemctl is-active --quiet "${s}" && PASS "${s} active" || FAIL "${s} not active"
    done

    hdr "Network exposure (listening sockets)"
    for p in 8000 5432; do
        addrs="$(ss -tlnH "sport = :${p}" | awk '{print $4}' | sort -u | tr '\n' ' ')"
        if [[ -z "${addrs}" ]]; then FAIL "nothing listening on ${p}"
        elif grep -qvE '^(127\.0\.0\.1|\[::1\]):' <<<"$(tr ' ' '\n' <<<"${addrs}" | sed '/^$/d')"; then FAIL "port ${p} listens beyond loopback: ${addrs}"
        else PASS "port ${p} loopback only (${addrs% })"; fi
    done

    hdr "Configuration"
    perms="$(stat -c '%U:%G %a' "${ENV_FILE}" 2>/dev/null)"
    [[ "${perms}" == "root:idps 640" ]] && PASS "env file ${perms}" || FAIL "env file permissions: ${perms:-missing}"
    grep -q '^DEBUG=False$' "${ENV_FILE}" && PASS "DEBUG=False" || FAIL "DEBUG is not False"
    grep -q '^IDPS_TRUST_XFF=False$' "${ENV_FILE}" && PASS "IDPS_TRUST_XFF=False (client IP from X-Real-IP)" || FAIL "IDPS_TRUST_XFF should be False on EC2"
    if bash "${MANAGE}" check --deploy --fail-level WARNING >/dev/null 2>&1; then PASS "manage.py check --deploy: no warnings"; else FAIL "manage.py check --deploy reports issues"; fi
    if git -C "${APP_DIR}" ls-files --error-unmatch .env >/dev/null 2>&1; then FAIL ".env is tracked in git"; else PASS "no .env tracked in git"; fi
    sec_updates="$(apt-get -s upgrade 2>/dev/null | grep -c '^Inst.*-security' || true)"
    [[ "${sec_updates}" -eq 0 ]] && PASS "no pending security updates" || FAIL "${sec_updates} pending security updates (sudo apt-get upgrade)"
    [[ -f /var/run/reboot-required ]] && INFO "reboot required after updates" || true

    hdr "T-14 Logs contain no secrets"
    check_secrets "${ENV_FILE}" /var/log/cloud-idps /var/log/nginx

    hdr "Backups"
    last="$(grep 'backup complete' /var/log/cloud-idps/backup.log 2>/dev/null | tail -1)"
    [[ -n "${last}" ]] && PASS "last backup: ${last}" || FAIL "no completed backup in /var/log/cloud-idps/backup.log"
    INFO "restore test: sudo bash ${APP_DIR}/infrastructure/deployment/restore_db.sh --test"

    hdr "T-12 Restart: service returns, data persists"
    count_events() { bash "${MANAGE}" shell -c "from apps.events.models import Event; print(Event.objects.count())" 2>/dev/null | tail -1; }
    before="$(count_events)"
    systemctl restart cloud-idps
    ok=0
    for _ in $(seq 1 10); do
        curl -fsS --max-time 3 http://127.0.0.1:8000/health/ 2>/dev/null | grep -q '"status": "ok"' && { ok=1; break; }
        sleep 2
    done
    after="$(count_events)"
    [[ ${ok} -eq 1 ]] && PASS "service healthy after restart" || FAIL "service not healthy after restart"
    if [[ -n "${before}" && -n "${after}" && "${after}" -ge "${before}" ]]; then
        PASS "events persisted across restart (${before} -> ${after})"
    else
        FAIL "event count before/after restart: ${before:-?} -> ${after:-?}"
    fi
    summary "host"
}

# Allow `source verify-deployment.sh` for testing the check functions.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    case "${1:-}" in
        remote) remote ;;
        host)   host ;;
        *) sed -n '2,14p' "$0"; exit 2 ;;
    esac
fi
