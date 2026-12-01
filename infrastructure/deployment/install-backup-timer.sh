#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Install the daily backup timer and run one backup immediately.
#   sudo BACKUP_BUCKET=<bucket> bash infrastructure/deployment/install-backup-timer.sh
# Prerequisites: bucket created (provision.sh bucket) and instance role
# attached (provision.sh role). Safe to re-run.
# ---------------------------------------------------------------------------
set -Eeuo pipefail

[[ ${EUID} -eq 0 ]] || { echo "ERROR: run with sudo." >&2; exit 1; }
[[ -n "${BACKUP_BUCKET:-}" ]] || { echo "ERROR: set BACKUP_BUCKET." >&2; exit 1; }
REPO_DIR="${REPO_DIR:-/srv/cloud-idps}"
imds_region() {  # region of this EC2 instance via IMDSv2 (token required)
    local t
    t="$(curl -fsS -m 2 -X PUT http://169.254.169.254/latest/api/token \
        -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' 2>/dev/null)" || return 1
    curl -fsS -m 2 -H "X-aws-ec2-metadata-token: ${t}" \
        http://169.254.169.254/latest/meta-data/placement/region 2>/dev/null
}
AWS_REGION="${AWS_REGION:-$(imds_region || true)}"
[[ -n "${AWS_REGION}" ]] || { echo "ERROR: AWS_REGION not set and not readable from instance metadata (IMDSv2)." >&2; exit 1; }
echo "==> Region ${AWS_REGION}"

# Keep /etc/cloud-idps as root:idps (the app reads cloud-idps.env from it).
[[ -d /etc/cloud-idps ]] || install -d -o root -g root -m 0750 /etc/cloud-idps
umask 077
printf 'BACKUP_BUCKET=%s\nAWS_REGION=%s\nDB_NAME=cloud_idps\n' \
    "${BACKUP_BUCKET}" "${AWS_REGION}" > /etc/cloud-idps/backup.env
umask 022
chmod 0755 "${REPO_DIR}/infrastructure/deployment/backup_db.sh" \
           "${REPO_DIR}/infrastructure/deployment/restore_db.sh"

install -m 0644 "${REPO_DIR}/infrastructure/systemd/cloud-idps-backup.service" /etc/systemd/system/
install -m 0644 "${REPO_DIR}/infrastructure/systemd/cloud-idps-backup.timer"   /etc/systemd/system/
install -d -m 0755 /var/log/cloud-idps
systemctl daemon-reload
systemctl enable --now cloud-idps-backup.timer >/dev/null

echo "==> Running the first backup now"
if systemctl start cloud-idps-backup.service; then
    tail -n 4 /var/log/cloud-idps/backup.log
else
    echo "Backup failed. Details:" >&2
    tail -n 20 /var/log/cloud-idps/backup.log >&2
    exit 1
fi
echo
systemctl list-timers cloud-idps-backup.timer --no-pager
echo "Restore test (Day 6 evidence): sudo bash ${REPO_DIR}/infrastructure/deployment/restore_db.sh --test"
