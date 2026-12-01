#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Cloud IDPS - PostgreSQL backup to S3 (run as root; scheduled by
# cloud-idps-backup.timer, see install-backup-timer.sh)
# ---------------------------------------------------------------------------
# 1. pg_dump (custom format) as the postgres OS user (peer auth, no password)
# 2. integrity check with pg_restore --list before anything is uploaded
# 3. upload to s3://$BACKUP_BUCKET/backups/ with the EC2 instance role
#    (no access keys; the role can put/get but NOT delete backups)
# 4. keep 7 days of local copies; S3 lifecycle keeps 30 days
#
# Manual run:  sudo BACKUP_BUCKET=<bucket> bash backup_db.sh
# ---------------------------------------------------------------------------
set -Eeuo pipefail

[[ ${EUID} -eq 0 ]] || { echo "ERROR: run as root (sudo)." >&2; exit 1; }
[[ -f /etc/cloud-idps/backup.env ]] && source /etc/cloud-idps/backup.env

BUCKET="${BACKUP_BUCKET:-}"
DB_NAME="${DB_NAME:-cloud_idps}"
BACKUP_DIR="${BACKUP_DIR:-/var/backups/cloud-idps}"
AWS_BIN="${AWS_BIN:-$(command -v aws || echo /snap/bin/aws)}"
imds_region() {  # region of this EC2 instance via IMDSv2 (token required)
    local t
    t="$(curl -fsS -m 2 -X PUT http://169.254.169.254/latest/api/token \
        -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' 2>/dev/null)" || return 1
    curl -fsS -m 2 -H "X-aws-ec2-metadata-token: ${t}" \
        http://169.254.169.254/latest/meta-data/placement/region 2>/dev/null
}
AWS_REGION="${AWS_REGION:-$(imds_region || true)}"
[[ -n "${AWS_REGION}" ]] || { echo "ERROR: AWS_REGION not set and not readable from instance metadata (IMDSv2)." >&2; exit 1; }
[[ -n "${BUCKET}" ]] || { echo "ERROR: BACKUP_BUCKET is not set (see /etc/cloud-idps/backup.env)." >&2; exit 1; }

ts="$(date -u +%Y%m%dT%H%M%SZ)"
file="cloud-idps-${DB_NAME}-${ts}.dump"
install -d -m 0700 "${BACKUP_DIR}"
path="${BACKUP_DIR}/${file}"

echo "$(date -u +%FT%TZ) backup start ${file}"
runuser -u postgres -- pg_dump --format=custom --no-owner --no-privileges "${DB_NAME}" > "${path}"
chmod 0600 "${path}"

objects="$(pg_restore --list "${path}" | grep -c ' TABLE DATA ' || true)"
size="$(stat -c %s "${path}")"
if [[ "${size}" -lt 1024 || "${objects}" -lt 1 ]]; then
    echo "ERROR: dump looks invalid (size=${size} bytes, table-data entries=${objects}); not uploading." >&2
    exit 1
fi
echo "    dump ok: ${size} bytes, ${objects} tables with data"

"${AWS_BIN}" s3 cp "${path}" "s3://${BUCKET}/backups/${file}" \
    --region "${AWS_REGION}" --only-show-errors
echo "    uploaded s3://${BUCKET}/backups/${file}"

find "${BACKUP_DIR}" -name 'cloud-idps-*.dump' -type f -mtime +7 -delete
echo "$(date -u +%FT%TZ) backup complete ${file}"
