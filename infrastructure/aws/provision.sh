#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Cloud IDPS - AWS account setup as code (run from your laptop / Codespace)
# ---------------------------------------------------------------------------
# Every subcommand is idempotent: it checks what exists and skips it, so it is
# safe to run on top of resources you already created in the console.
#
#   export AWS_PROFILE=cloud-idps AWS_REGION=eu-west-1
#   export INSTANCE_ID=i-0123... BUCKET=cloud-idps-<suffix> ALERT_EMAIL=you@example.com
#   bash infrastructure/aws/provision.sh status      # read-only overview
#   bash infrastructure/aws/provision.sh all         # everything below, in order
#
# Subcommands
#   budget    Monthly cost budget, e-mail at 50/80/100% actual + 100% forecast
#   bucket    Private, encrypted, versioned S3 bucket (backups + CloudTrail)
#   trail     Multi-region CloudTrail (management events) -> S3, log validation
#   role      Least-privilege EC2 role + instance profile, attached to INSTANCE_ID
#   logs      CloudWatch log groups /cloud-idps/{app,nginx,system}, 14-day retention
#   alarms    SNS e-mail topic + alarms: CPU, status check, memory, disk,
#             IDPS block events, Nginx 5xx
#   sg-audit  Read-only check of the instance's security groups
#   status    Read-only summary of all of the above
#
# Variables: AWS_PROFILE, AWS_REGION (else the profile's region; required),
#            INSTANCE_ID, BUCKET,
#            ALERT_EMAIL, BUDGET_USD (default 10), ADMIN_IP (for sg-audit)
# Nothing here prints or stores credentials. Alarms/metrics may cost a few
# cents per month; see docs/aws-infrastructure.md for the cost note.
# ---------------------------------------------------------------------------
set -Eeuo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
POL="${HERE}/policies"
command -v aws >/dev/null || { echo "ERROR: AWS CLI v2 not found" >&2; exit 1; }
# No silent default: resources must land in the region the instance lives in.
AWS_REGION="${AWS_REGION:-$(aws configure get region 2>/dev/null || true)}"
[[ -n "${AWS_REGION}" ]] || {
    echo "ERROR: no region. Set AWS_REGION (e.g. export AWS_REGION=eu-west-1) or a region in the AWS profile." >&2
    exit 1
}
export AWS_REGION
export AWS_DEFAULT_REGION="${AWS_REGION}"
export AWS_PAGER=""
BUDGET_USD="${BUDGET_USD:-10}"
ROLE="cloud-idps-ec2-role"
PROFILE_NAME="cloud-idps-ec2-profile"
TRAIL="cloud-idps-trail"
TOPIC="cloud-idps-alerts"
LOG_GROUPS=(/cloud-idps/app /cloud-idps/nginx /cloud-idps/system)
RETENTION_DAYS=14

ok()   { printf '  \033[32m[ok]\033[0m %s\n' "$*"; }
add()  { printf '  \033[36m[+]\033[0m  %s\n' "$*"; }
bad()  { printf '  \033[31m[!!]\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m[??]\033[0m %s\n' "$*"; }
need() { for v in "$@"; do [[ -n "${!v:-}" ]] || { echo "ERROR: set $v" >&2; exit 1; }; done; }
hdr()  { printf '\n\033[1m%s\033[0m\n' "$*"; }

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)" \
    || { echo "ERROR: not signed in. Run: aws sso login --profile \$AWS_PROFILE" >&2; exit 1; }

render() {  # render <template> -> path of a temp file with placeholders filled
    local out
    out="$(mktemp)"
    sed -e "s/__ACCOUNT_ID__/${ACCOUNT_ID}/g" -e "s/__REGION__/${AWS_REGION}/g" \
        -e "s/__BUCKET__/${BUCKET:-__BUCKET__}/g" -e "s/__BUDGET_USD__/${BUDGET_USD}/g" \
        -e "s/__ALERT_EMAIL__/${ALERT_EMAIL:-__ALERT_EMAIL__}/g" "$1" > "${out}"
    echo "${out}"
}

# ------------------------------------------------------------------ budget --
do_budget() {
    hdr "Budget (${BUDGET_USD} USD/month)"
    need ALERT_EMAIL
    if aws budgets describe-budget --account-id "${ACCOUNT_ID}" --budget-name cloud-idps-monthly >/dev/null 2>&1; then
        ok "budget cloud-idps-monthly exists"
    else
        aws budgets create-budget --account-id "${ACCOUNT_ID}" \
            --budget "file://$(render "${POL}/budget.json")" \
            --notifications-with-subscribers "file://$(render "${POL}/budget-notifications.json")"
        add "budget created; alerts go to ${ALERT_EMAIL} (alerts do not cap spending)"
    fi
}

# ------------------------------------------------------------------ bucket --
do_bucket() {
    hdr "S3 bucket ${BUCKET:-?}"
    need BUCKET
    if aws s3api head-bucket --bucket "${BUCKET}" >/dev/null 2>&1; then
        ok "bucket exists"
    else
        if [[ "${AWS_REGION}" == "us-east-1" ]]; then
            # us-east-1 rejects an explicit LocationConstraint
            aws s3api create-bucket --bucket "${BUCKET}" >/dev/null
        else
            aws s3api create-bucket --bucket "${BUCKET}" \
                --create-bucket-configuration "LocationConstraint=${AWS_REGION}" >/dev/null
        fi
        add "bucket created in ${AWS_REGION}"
    fi
    aws s3api put-public-access-block --bucket "${BUCKET}" --public-access-block-configuration \
        BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
    aws s3api put-bucket-encryption --bucket "${BUCKET}" --server-side-encryption-configuration \
        '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"},"BucketKeyEnabled":true}]}'
    aws s3api put-bucket-versioning --bucket "${BUCKET}" --versioning-configuration Status=Enabled
    aws s3api put-bucket-policy --bucket "${BUCKET}" --policy "file://$(render "${POL}/s3-bucket-policy.json")"
    aws s3api put-bucket-lifecycle-configuration --bucket "${BUCKET}" \
        --lifecycle-configuration "file://${POL}/s3-lifecycle.json"
    ok "public access blocked, SSE-S3, versioning, TLS-only policy, lifecycle (backups 30d, trail 90d)"
}

# ------------------------------------------------------------------- trail --
do_trail() {
    hdr "CloudTrail ${TRAIL}"
    need BUCKET
    if aws cloudtrail get-trail --name "${TRAIL}" >/dev/null 2>&1; then
        ok "trail exists"
    else
        aws cloudtrail create-trail --name "${TRAIL}" --s3-bucket-name "${BUCKET}" \
            --s3-key-prefix cloudtrail --is-multi-region-trail --enable-log-file-validation >/dev/null
        add "trail created (multi-region, log file validation)"
    fi
    aws cloudtrail start-logging --name "${TRAIL}"
    ok "logging: $(aws cloudtrail get-trail-status --name "${TRAIL}" --query IsLogging --output text)"
}

# -------------------------------------------------------------------- role --
do_role() {
    hdr "EC2 instance role ${ROLE}"
    need BUCKET INSTANCE_ID
    if aws iam get-role --role-name "${ROLE}" >/dev/null 2>&1; then
        ok "role exists"
    else
        aws iam create-role --role-name "${ROLE}" \
            --assume-role-policy-document "file://${POL}/ec2-trust-policy.json" \
            --description "Cloud IDPS host: SSM, CloudWatch agent, S3 backups (no delete)" >/dev/null
        add "role created"
    fi
    aws iam put-role-policy --role-name "${ROLE}" --policy-name cloud-idps-least-privilege \
        --policy-document "file://$(render "${POL}/ec2-instance-policy.json")"
    aws iam attach-role-policy --role-name "${ROLE}" \
        --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
    ok "inline least-privilege policy + AmazonSSMManagedInstanceCore"

    if aws iam get-instance-profile --instance-profile-name "${PROFILE_NAME}" >/dev/null 2>&1; then
        ok "instance profile exists"
    else
        aws iam create-instance-profile --instance-profile-name "${PROFILE_NAME}" >/dev/null
        aws iam add-role-to-instance-profile --instance-profile-name "${PROFILE_NAME}" --role-name "${ROLE}"
        add "instance profile created; waiting 10s for IAM propagation"
        sleep 10
    fi

    current="$(aws ec2 describe-iam-instance-profile-associations \
        --filters "Name=instance-id,Values=${INSTANCE_ID}" "Name=state,Values=associated" \
        --query 'IamInstanceProfileAssociations[0].[AssociationId,IamInstanceProfile.Arn]' --output text)"
    if [[ "${current}" == "None"* || -z "${current}" ]]; then
        aws ec2 associate-iam-instance-profile --instance-id "${INSTANCE_ID}" \
            --iam-instance-profile "Name=${PROFILE_NAME}" >/dev/null
        add "profile attached to ${INSTANCE_ID}"
    elif [[ "${current}" == *"/${PROFILE_NAME}" ]]; then
        ok "profile already attached to ${INSTANCE_ID}"
    else
        bad "${INSTANCE_ID} already has another profile: ${current#*	}"
        bad "replace it in the console (EC2 > Actions > Security > Modify IAM role), or detach it and re-run"
    fi
}

# -------------------------------------------------------------------- logs --
do_logs() {
    hdr "CloudWatch log groups"
    for g in "${LOG_GROUPS[@]}"; do
        if [[ "$(aws logs describe-log-groups --log-group-name-prefix "${g}" \
                --query "logGroups[?logGroupName=='${g}'] | length(@)" --output text)" == "1" ]]; then
            ok "${g} exists"
        else
            aws logs create-log-group --log-group-name "${g}"
            add "${g} created"
        fi
        aws logs put-retention-policy --log-group-name "${g}" --retention-in-days "${RETENTION_DAYS}"
    done
    ok "retention ${RETENTION_DAYS} days"

    # IDPS evidence in CloudWatch: count block events and Nginx 5xx responses.
    aws logs put-metric-filter --log-group-name /cloud-idps/app --filter-name idps-blocked-ip \
        --filter-pattern '"BLOCKED"' --metric-transformations \
        metricName=BlockedIPs,metricNamespace=CloudIDPS,metricValue=1,defaultValue=0
    aws logs put-metric-filter --log-group-name /cloud-idps/nginx --filter-name nginx-5xx \
        --filter-pattern '[ip, ident, user, timestamp, request, status=5*, size, referer, agent]' \
        --metric-transformations metricName=Nginx5xx,metricNamespace=CloudIDPS,metricValue=1,defaultValue=0
    ok "metric filters CloudIDPS/BlockedIPs and CloudIDPS/Nginx5xx"
}

# ------------------------------------------------------------------ alarms --
do_alarms() {
    hdr "SNS topic + CloudWatch alarms"
    need INSTANCE_ID ALERT_EMAIL
    topic_arn="$(aws sns create-topic --name "${TOPIC}" --query TopicArn --output text)"
    subscribed="$(aws sns list-subscriptions-by-topic --topic-arn "${topic_arn}" \
        --query "Subscriptions[?Endpoint=='${ALERT_EMAIL}'] | length(@)" --output text)"
    if [[ "${subscribed}" == "0" ]]; then
        aws sns subscribe --topic-arn "${topic_arn}" --protocol email --notification-endpoint "${ALERT_EMAIL}" >/dev/null
        add "subscription sent: CONFIRM the e-mail AWS sends to ${ALERT_EMAIL}"
    else
        ok "${ALERT_EMAIL} subscribed"
    fi
    dim="Name=InstanceId,Value=${INSTANCE_ID}"
    alarm() {  # name metric namespace stat threshold periods period [dims...]
        local name="$1" metric="$2" ns="$3" stat="$4" thr="$5" n="$6" period="$7"; shift 7
        aws cloudwatch put-metric-alarm --alarm-name "${name}" --namespace "${ns}" \
            --metric-name "${metric}" --statistic "${stat}" --period "${period}" \
            --evaluation-periods "${n}" --threshold "${thr}" \
            --comparison-operator GreaterThanOrEqualToThreshold \
            --treat-missing-data notBreaching --alarm-actions "${topic_arn}" "$@"
        ok "alarm ${name}"
    }
    alarm cloud-idps-cpu-high        CPUUtilization        AWS/EC2   Average 80 2 300 --dimensions "${dim}"
    alarm cloud-idps-status-check    StatusCheckFailed     AWS/EC2   Maximum 1  2 60  --dimensions "${dim}"
    alarm cloud-idps-memory-high     mem_used_percent      CWAgent   Average 90 2 300 --dimensions "${dim}"
    alarm cloud-idps-disk-high       disk_used_percent     CWAgent   Average 85 1 300 \
        --dimensions "${dim}" Name=path,Value=/ Name=fstype,Value=ext4
    alarm cloud-idps-ip-blocked      BlockedIPs            CloudIDPS Sum     1  1 60
    alarm cloud-idps-nginx-5xx       Nginx5xx              CloudIDPS Sum     10 1 300
}

# ---------------------------------------------------------------- sg-audit --
do_sg_audit() {
    hdr "Security group audit for ${INSTANCE_ID:-?}"
    need INSTANCE_ID
    sgs="$(aws ec2 describe-instances --instance-ids "${INSTANCE_ID}" \
        --query 'Reservations[0].Instances[0].SecurityGroups[].GroupId' --output text)"
    problems=0; warnings=0; have80=0; have443=0
    for sg in ${sgs}; do
        echo "  ${sg}:"
        while read -r proto from to cidr; do
            [[ -z "${proto}" ]] && continue
            port="${from}"; [[ "${from}" != "${to}" ]] && port="${from}-${to}"
            [[ "${proto}" == "-1" ]] && port="ALL"
            line="${proto}/${port} from ${cidr}"
            world=0; [[ "${cidr}" == "0.0.0.0/0" || "${cidr}" == "::/0" ]] && world=1
            if [[ "${proto}" == "tcp" && ( "${port}" == "80" || "${port}" == "443" ) ]]; then
                ok "${line}"
                if [[ "${cidr}" == "0.0.0.0/0" && "${port}" == "80" ]]; then have80=1; fi
                if [[ "${cidr}" == "0.0.0.0/0" && "${port}" == "443" ]]; then have443=1; fi
            elif [[ "${proto}" == "tcp" && "${port}" == "22" ]]; then
                if [[ ${world} -eq 1 ]]; then
                    bad "${line}  (FAIL: SSH open to the world)"; problems=$((problems+1))
                elif [[ -n "${ADMIN_IP:-}" && "${cidr}" != "${ADMIN_IP}/32" ]]; then
                    warn "${line}  (SSH not from ADMIN_IP ${ADMIN_IP}/32 - stale IP?)"; warnings=$((warnings+1))
                else
                    ok "${line}"
                fi
            else
                bad "${line}  (FAIL: should not be open)"; problems=$((problems+1))
            fi
        done < <(aws ec2 describe-security-groups --group-ids "${sg}" --output text --query \
            'SecurityGroups[0].IpPermissions[].[IpProtocol, FromPort, ToPort, join(`,`, [IpRanges[].CidrIp, Ipv6Ranges[].CidrIpv6][])]' \
            | awk '{n=split($4,c,","); for(i=1;i<=n;i++) print $1, $2, $3, c[i]}')
    done
    # Required: the site and Let's Encrypt (HTTP-01 on port 80) must be reachable.
    [[ ${have80}  -eq 1 ]] || { bad "tcp/80 from 0.0.0.0/0 missing  (FAIL: required for HTTP->HTTPS and Let's Encrypt)"; problems=$((problems+1)); }
    [[ ${have443} -eq 1 ]] || { bad "tcp/443 from 0.0.0.0/0 missing  (FAIL: required for HTTPS)"; problems=$((problems+1)); }
    if [[ ${problems} -eq 0 ]]; then
        note=""; [[ ${warnings} -gt 0 ]] && note=" (${warnings} warning(s))"
        ok "80/443 public, nothing else open, SSH restricted${note}"
    else
        bad "${problems} rule(s) to fix, ${warnings} warning(s)"
        return 1
    fi
}

# ------------------------------------------------------------------ status --
do_status() {
    hdr "Account ${ACCOUNT_ID}, region ${AWS_REGION}"
    aws budgets describe-budget --account-id "${ACCOUNT_ID}" --budget-name cloud-idps-monthly >/dev/null 2>&1 \
        && ok "budget" || bad "budget missing"
    if [[ -n "${BUCKET:-}" ]] && aws s3api head-bucket --bucket "${BUCKET}" >/dev/null 2>&1; then ok "bucket ${BUCKET}"; else bad "bucket missing (BUCKET=${BUCKET:-unset})"; fi
    if aws cloudtrail get-trail-status --name "${TRAIL}" --query IsLogging --output text 2>/dev/null | grep -q True; then ok "CloudTrail logging"; else bad "CloudTrail not logging"; fi
    aws iam get-role --role-name "${ROLE}" >/dev/null 2>&1 && ok "IAM role" || bad "IAM role missing"
    if [[ -n "${INSTANCE_ID:-}" ]]; then
        aws ec2 describe-instances --instance-ids "${INSTANCE_ID}" --output table --query \
            'Reservations[0].Instances[0].{State:State.Name,Type:InstanceType,PublicIP:PublicIpAddress,Profile:IamInstanceProfile.Arn}'
    fi
    for g in "${LOG_GROUPS[@]}"; do
        n="$(aws logs describe-log-groups --log-group-name-prefix "${g}" --query "logGroups[?logGroupName=='${g}'] | length(@)" --output text)"
        [[ "${n}" == "1" ]] && ok "log group ${g}" || bad "log group ${g} missing"
    done
    aws cloudwatch describe-alarms --alarm-name-prefix cloud-idps- --output table \
        --query 'MetricAlarms[].{Alarm:AlarmName,State:StateValue}' || true
}

case "${1:-}" in
    budget)   do_budget ;;
    bucket)   do_bucket ;;
    trail)    do_trail ;;
    role)     do_role ;;
    logs)     do_logs ;;
    alarms)   do_alarms ;;
    sg-audit) do_sg_audit ;;
    status)   do_status ;;
    all)      do_budget; do_bucket; do_trail; do_role; do_logs; do_alarms; do_sg_audit ;;
    *) sed -n '2,30p' "$0"; exit 2 ;;
esac
