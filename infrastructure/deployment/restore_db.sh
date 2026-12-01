#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Cloud IDPS - restore a PostgreSQL backup (run as root on the EC2 host)
# ---------------------------------------------------------------------------
#   sudo bash restore_db.sh --test                 # Day 6 restore test (safe)
#   sudo bash restore_db.sh --test <s3-key|file>   # test a specific backup
#   sudo bash restore_db.sh --live <s3-key|file> --yes   # replace the live DB
#
# --test  Downloads the latest backup (or the one given), restores it into a
#         scratch database, compares per-table row counts with the live DB,
#         prints a report for the evidence folder, then drops the scratch DB.
#         The live database and service are never touched.
# --live  Stops cloud-idps, takes a safety dump of the current DB, recreates
#         the database from the backup, starts the service and checks
#         /health/. Requires --yes.
# ---------------------------------------------------------------------------
set -Eeuo pipefail

[[ ${EUID} -eq 0 ]] || { echo "ERROR: run as root (sudo)." >&2; exit 1; }
[[ -f /etc/cloud-idps/backup.env ]] && source /etc/cloud-idps/backup.env

MODE="${1:-}"; SOURCE="${2:-}"; CONFIRM="${3:-}"
[[ "${SOURCE}" == "--yes" ]] && { CONFIRM="--yes"; SOURCE=""; }
BUCKET="${BACKUP_BUCKET:-}"
DB_NAME="${DB_NAME:-cloud_idps}"
DB_OWNER="${DB_OWNER:-idps}"
SCRATCH_DB="${DB_NAME}_restore_test"
SERVICE="${SERVICE:-cloud-idps}"
AWS_BIN="${AWS_BIN:-$(command -v aws || echo /snap/bin/aws)}"
imds_region() {  # region of this EC2 instance via IMDSv2 (token required)
    local t
    t="$(curl -fsS -m 2 -X PUT http://169.254.169.254/latest/api/token \
        -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' 2>/dev/null)" || return 1
    curl -fsS -m 2 -H "X-aws-ec2-metadata-token: ${t}" \
        http://169.254.169.254/latest/meta-data/placement/region 2>/dev/null
}
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
chmod 0755 "${WORK}"   # postgres must read the dump file

pg()  { PGOPTIONS='-c client_min_messages=warning' runuser -u postgres -- psql -X -q -v ON_ERROR_STOP=1 "$@"; }

usage() { sed -n '2,17p' "$0"; exit 2; }
[[ "${MODE}" == "--test" || "${MODE}" == "--live" ]] || usage

# ------------------------------------------------------------ fetch dump --
dump="${WORK}/restore.dump"
if [[ -n "${SOURCE}" && -f "${SOURCE}" ]]; then
    cp "${SOURCE}" "${dump}"
    label="${SOURCE}"
else
    [[ -n "${BUCKET}" ]] || { echo "ERROR: BACKUP_BUCKET not set and no local file given." >&2; exit 1; }
    AWS_REGION="${AWS_REGION:-$(imds_region || true)}"
    [[ -n "${AWS_REGION}" ]] || { echo "ERROR: AWS_REGION not set and not readable from instance metadata (IMDSv2)." >&2; exit 1; }
    key="${SOURCE}"
    if [[ -z "${key}" ]]; then
        key="$("${AWS_BIN}" s3api list-objects-v2 --bucket "${BUCKET}" --prefix backups/ \
            --region "${AWS_REGION}" --query 'sort_by(Contents,&LastModified)[-1].Key' --output text)"
        [[ "${key}" != "None" && -n "${key}" ]] || { echo "ERROR: no backups found in s3://${BUCKET}/backups/" >&2; exit 1; }
    fi
    "${AWS_BIN}" s3 cp "s3://${BUCKET}/${key}" "${dump}" --region "${AWS_REGION}" --only-show-errors
    label="s3://${BUCKET}/${key}"
fi
chmod 0644 "${dump}"
pg_restore --list "${dump}" >/dev/null || { echo "ERROR: ${label} is not a valid pg_dump archive." >&2; exit 1; }
echo "==> Backup: ${label} ($(stat -c %s "${dump}") bytes)"

counts() {  # counts <db> -> "table count" lines for every user table
    runuser -u postgres -- psql -X -At -d "$1" -c "
        SELECT relname || ' ' || (xpath('/row/c/text()',
               query_to_xml(format('SELECT count(*) AS c FROM %I.%I', schemaname, relname),
                            false, true, '')))[1]::text
          FROM pg_stat_user_tables ORDER BY relname;"
}

# ------------------------------------------------------------- test mode --
if [[ "${MODE}" == "--test" ]]; then
    started="$(date +%s)"
    pg -c "DROP DATABASE IF EXISTS ${SCRATCH_DB}"
    pg -c "CREATE DATABASE ${SCRATCH_DB} OWNER ${DB_OWNER}"
    runuser -u postgres -- pg_restore --no-owner --role="${DB_OWNER}" --exit-on-error -d "${SCRATCH_DB}" "${dump}"
    elapsed=$(( $(date +%s) - started ))

    counts "${SCRATCH_DB}" > "${WORK}/restored.txt"
    counts "${DB_NAME}"   > "${WORK}/live.txt"
    echo
    printf '%-40s %12s %12s  %s\n' "TABLE" "RESTORED" "LIVE NOW" "RESULT"
    fail=0
    while read -r table restored; do
        live="$(awk -v t="${table}" '$1==t{print $2}' "${WORK}/live.txt")"
        if [[ -z "${live}" ]]; then result="MISSING IN LIVE"; fail=1
        elif [[ "${restored}" -eq "${live}" ]]; then result="match"
        elif [[ "${restored}" -lt "${live}" ]]; then result="ok (rows added since backup)"
        else result="CHECK (more rows in backup)"; fi
        printf '%-40s %12s %12s  %s\n' "${table}" "${restored}" "${live}" "${result}"
    done < "${WORK}/restored.txt"
    missing="$(comm -13 <(cut -d' ' -f1 "${WORK}/restored.txt" | sort) <(cut -d' ' -f1 "${WORK}/live.txt" | sort) || true)"
    if [[ -n "${missing}" ]]; then echo "Tables in live DB but not in backup: ${missing}"; fail=1; fi

    pg -c "DROP DATABASE ${SCRATCH_DB}"
    echo
    echo "Restore time: ${elapsed}s. Tables restored: $(wc -l < "${WORK}/restored.txt"). Scratch DB dropped."
    if [[ ${fail} -eq 0 ]]; then echo "RESULT: RESTORE TEST PASSED"; else echo "RESULT: RESTORE TEST FAILED"; exit 1; fi
    exit 0
fi

# ------------------------------------------------------------- live mode --
[[ "${CONFIRM}" == "--yes" ]] || { echo "Refusing to replace the live database without --yes." >&2; exit 1; }
safety="/var/backups/cloud-idps/pre-restore-$(date -u +%Y%m%dT%H%M%SZ).dump"
install -d -m 0700 /var/backups/cloud-idps
echo "==> Safety dump of current DB -> ${safety}"
runuser -u postgres -- pg_dump --format=custom --no-owner --no-privileges "${DB_NAME}" > "${safety}"
chmod 0600 "${safety}"

echo "==> Stopping ${SERVICE}"
systemctl stop "${SERVICE}"
pg -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${DB_NAME}' AND pid <> pg_backend_pid()" >/dev/null
pg -c "DROP DATABASE ${DB_NAME}"
pg -c "CREATE DATABASE ${DB_NAME} OWNER ${DB_OWNER}"
pg -c "REVOKE ALL ON DATABASE ${DB_NAME} FROM PUBLIC"
runuser -u postgres -- pg_restore --no-owner --role="${DB_OWNER}" --exit-on-error -d "${DB_NAME}" "${dump}"

echo "==> Starting ${SERVICE}"
systemctl start "${SERVICE}"
for _ in 1 2 3 4 5 6; do
    if curl -fsS --max-time 3 http://127.0.0.1:8000/health/ | grep -q '"status": "ok"'; then
        echo "Live restore complete from ${label}. Safety dump kept at ${safety}."
        exit 0
    fi
    sleep 2
done
echo "ERROR: service unhealthy after restore. Roll back with: sudo bash $0 --live ${safety} --yes" >&2
exit 1
