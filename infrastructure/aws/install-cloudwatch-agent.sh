#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Install and start the CloudWatch agent on the EC2 host (Ubuntu 24.04).
#   sudo bash infrastructure/aws/install-cloudwatch-agent.sh
#
# Prerequisites: the instance role from provision.sh is attached (the agent
# uses it; no access keys), and the /cloud-idps/* log groups exist
# (`bash provision.sh logs` from your laptop). Safe to re-run: it re-applies
# the config from the repo.
# ---------------------------------------------------------------------------
set -Eeuo pipefail

[[ ${EUID} -eq 0 ]] || { echo "ERROR: run with sudo." >&2; exit 1; }
REPO_DIR="${REPO_DIR:-/srv/cloud-idps}"
CONFIG_SRC="${REPO_DIR}/infrastructure/aws/cloudwatch/amazon-cloudwatch-agent.json"
CONFIG_DST="/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json"
CTL="/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl"

case "$(dpkg --print-architecture)" in
    amd64) arch="amd64" ;;
    arm64) arch="arm64" ;;
    *) echo "ERROR: unsupported architecture" >&2; exit 1 ;;
esac

if [[ ! -x "${CTL}" ]]; then
    echo "==> Downloading the CloudWatch agent (${arch})"
    tmp="$(mktemp -d)"
    trap 'rm -rf "${tmp}"' EXIT
    curl -fsSL -o "${tmp}/agent.deb" \
        "https://amazoncloudwatch-agent.s3.amazonaws.com/ubuntu/${arch}/latest/amazon-cloudwatch-agent.deb"
    dpkg -i -E "${tmp}/agent.deb" >/dev/null
fi

# Least privilege: the agent runs as cwagent; the adm group can read the Nginx
# and auth logs. App logs in /var/log/cloud-idps are world-readable (no secrets).
usermod -aG adm cwagent
touch /var/log/cloud-idps/backup.log 2>/dev/null || true

echo "==> Applying config from the repo"
install -m 0644 "${CONFIG_SRC}" "${CONFIG_DST}"
"${CTL}" -a fetch-config -m ec2 -s -c "file:${CONFIG_DST}" >/dev/null
sleep 3
"${CTL}" -a status | grep -E '"status"|"configstatus"'
echo "Done. Logs appear under /cloud-idps/* in CloudWatch within ~1 minute."
echo "Agent's own log: /opt/aws/amazon-cloudwatch-agent/logs/amazon-cloudwatch-agent.log"
