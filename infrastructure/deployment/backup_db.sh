#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Cloud IDPS - PostgreSQL backup to S3 (TEMPLATE)
# ---------------------------------------------------------------------------
# Dumps the database, compresses it, uploads it to S3 using the EC2 instance
# role (NO access keys), and prunes local copies older than 7 days.
# Schedule via cron/systemd-timer on the app host. Replace __BUCKET__ and set
# PGDATABASE / PGUSER / PGHOST to the confirmed values (or export them in the
# environment / ~/.pgpass before running). Review before enabling.
# ---------------------------------------------------------------------------
set -euo pipefail

BUCKET="${BACKUP_BUCKET:-__BUCKET__}"
PGDATABASE="${PGDATABASE:-cloud_idps}"
PGUSER="${PGUSER:-idps}"
PGHOST="${PGHOST:-127.0.0.1}"
BACKUP_DIR="${BACKUP_DIR:-/var/backups/cloud-idps}"
AWS_REGION="${AWS_REGION:-eu-west-1}"

export PGDATABASE PGUSER PGHOST

timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
filename="cloud-idps-${PGDATABASE}-${timestamp}.sql.gz"
mkdir -p "${BACKUP_DIR}"
local_path="${BACKUP_DIR}/${filename}"

echo "Creating database dump: ${local_path}"
# Password comes from ~/.pgpass or PGPASSWORD in the environment, never on CLI.
pg_dump --no-owner --no-privileges | gzip -9 > "${local_path}"

echo "Uploading to s3://${BUCKET}/backups/${filename} (instance role)"
aws s3 cp "${local_path}" "s3://${BUCKET}/backups/${filename}" \
    --region "${AWS_REGION}" \
    --only-show-errors

echo "Pruning local backups older than 7 days in ${BACKUP_DIR}"
find "${BACKUP_DIR}" -name 'cloud-idps-*.sql.gz' -type f -mtime +7 -delete

echo "Backup complete: ${filename}"
