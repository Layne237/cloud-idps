# Deployment runbook (Member 1)

Follow this top to bottom. Every script is idempotent, so if you already did a
step by hand in the console, the script detects it and skips it. Each step has
a **Check** line: if the check already passes, move on.

Where each command runs:

| Label | Where | Identity |
|-------|-------|----------|
| **Laptop** | Your laptop or a Codespace, with AWS CLI v2 | IAM Identity Center (SSO) profile |
| **EC2** | SSH or Session Manager shell on the instance | `ubuntu` user (uses `sudo` where shown) |

## 0. Values you need

```bash
# Laptop (put these in your shell, never in Git)
export AWS_PROFILE=cloud-idps AWS_REGION=eu-west-1
export INSTANCE_ID=i-xxxxxxxxxxxxxxxxx          # EC2 > Instances
export BUCKET=cloud-idps-<your-suffix>          # globally unique, lowercase
export ALERT_EMAIL=martinsong564@gmail.com
export ADMIN_IP=$(curl -s https://checkip.amazonaws.com)   # your current public IP
export DOMAIN=<name>.duckdns.org                # see step 2
```

## 1. AWS account resources (Laptop)

```bash
aws sso login --profile "$AWS_PROFILE"
bash infrastructure/aws/provision.sh status     # read-only: what exists already
```

Then run the missing parts, or `all`:

| Step | Command | Creates | Check |
|------|---------|---------|-------|
| 1a | `provision.sh budget` | Monthly budget, e-mails at 50/80/100% + forecast | `status` shows "budget" |
| 1b | `provision.sh bucket` | Private S3 bucket: encrypted, versioned, TLS-only, lifecycle | `status` shows the bucket |
| 1c | `provision.sh trail` | Multi-region CloudTrail to `s3://$BUCKET/cloudtrail/` | "CloudTrail logging" |
| 1d | `provision.sh role` | Least-privilege instance role, attached to `$INSTANCE_ID` | Profile shown in `status` |
| 1e | `provision.sh logs` | `/cloud-idps/{app,nginx,system}` log groups + metric filters | 3 log groups listed |
| 1f | `provision.sh alarms` | SNS topic + 6 alarms | Alarms table, state OK/INSUFFICIENT_DATA |
| 1g | `provision.sh sg-audit` | Nothing (read-only) | "only 80/443 public; SSH restricted" |

After 1f, **confirm the subscription e-mail** AWS sends to `ALERT_EMAIL`,
otherwise alarms are silent. If 1g reports problems, fix the security group in
the console: inbound 80 and 443 from anywhere, 22 from `ADMIN_IP/32` only,
nothing else.

## 2. DNS name (once)

Let's Encrypt needs a DNS name, not a bare EC2 address.

1. Sign in at [duckdns.org](https://www.duckdns.org) (free) and create a
   subdomain, e.g. `cloud-idps`.
2. Set its IP to the instance's public IPv4 (EC2 console).
3. Check: `getent hosts cloud-idps.duckdns.org` returns that IP.

If you stop/start the instance without an Elastic IP, the public IP changes:
update DuckDNS before the demo.

## 3. Code on the instance (EC2)

The repository is private, so the instance needs a read-only deploy key.

```bash
ssh-keygen -t ed25519 -N "" -f ~/.ssh/cloud_idps_deploy -C "cloud-idps EC2 deploy key"
cat ~/.ssh/cloud_idps_deploy.pub
```

GitHub → `Layne237/cloud-idps` → Settings → Deploy keys → Add key → paste,
**leave "Allow write access" unticked**. Then:

```bash
cat >> ~/.ssh/config <<'EOF'
Host github.com
    IdentityFile ~/.ssh/cloud_idps_deploy
    IdentitiesOnly yes
EOF
ssh -T git@github.com            # "Hi Layne237/cloud-idps! You've successfully authenticated"
sudo install -d -o ubuntu -g ubuntu /srv/cloud-idps
git clone git@github.com:Layne237/cloud-idps.git /srv/cloud-idps
```

Check: `git -C /srv/cloud-idps log --oneline -1` shows the latest `main`
commit. If you cloned somewhere else earlier (e.g. `~/cloud-idps`), clone again
here: the service sandbox cannot read home directories.

## 4. Bootstrap the server (EC2)

```bash
sudo DOMAIN=cloud-idps.duckdns.org CERTBOT_EMAIL=martinsong564@gmail.com \
     ADMIN_IP=<your public IP> \
     bash /srv/cloud-idps/infrastructure/deployment/bootstrap-ec2.sh
```

What it does, in order: packages, `idps` service user, permissions, PostgreSQL
bound to localhost (role + database), `/etc/cloud-idps/cloud-idps.env` with a
fresh `SECRET_KEY` (root:idps 0640), virtualenv, migrations, static files,
`check --deploy`, systemd service, Nginx, Let's Encrypt certificate with
auto-renewal, final health check.

Check: the script ends with `https://<domain>/health/ -> {"status": "ok", ...}`
and shows ports 8000 and 5432 on `127.0.0.1` only.

Create the admin account:

```bash
bash /srv/cloud-idps/infrastructure/deployment/manage.sh createsuperuser
```

Admin site: `https://<domain>/site-admin/` · IDPS dashboard: `https://<domain>/idps/`.

## 5. Backups and monitoring (EC2)

Needs step 1b (bucket) and 1d (role).

```bash
sudo BACKUP_BUCKET=$BUCKET bash /srv/cloud-idps/infrastructure/deployment/install-backup-timer.sh
sudo bash /srv/cloud-idps/infrastructure/aws/install-cloudwatch-agent.sh
```

Check: the first backup prints `backup complete`; CloudWatch → Log groups →
`/cloud-idps/app` shows streams within a minute.

## 6. Verify and collect evidence

```bash
# Laptop (from outside AWS): HTTPS, headers, certificate, T-13 port exposure
DOMAIN=$DOMAIN bash infrastructure/deployment/verify-deployment.sh remote \
  | tee docs/evidence/verify-remote-$(date +%F).txt

# EC2: services, loopback-only ports, env perms, T-14 secrets, T-12 restart
sudo bash /srv/cloud-idps/infrastructure/deployment/verify-deployment.sh host \
  | tee /tmp/verify-host-$(date +%F).txt

# EC2: Day 6 restore test (scratch database; live data untouched)
sudo bash /srv/cloud-idps/infrastructure/deployment/restore_db.sh --test \
  | tee /tmp/restore-test-$(date +%F).txt
```

Copy the `/tmp/*.txt` files into `docs/evidence/` (scp or paste) and commit
them. Screenshots to capture are listed in
[m1-evidence-checklist.md](m1-evidence-checklist.md).

## Routine deploy (after a PR is merged into main)

```bash
cd /srv/cloud-idps && bash infrastructure/deployment/deploy.sh
```

Pull → pinned dependencies → migrate → collectstatic → `check --deploy` →
restart → health check. It prints the previous and new commit.

## Rollback

```bash
cd /srv/cloud-idps
git log --oneline -10                    # pick the last good commit
git checkout <good-sha>
SKIP_PULL=1 bash infrastructure/deployment/deploy.sh
```

If a migration must be undone first:
`bash infrastructure/deployment/manage.sh migrate <app> <previous_migration>`.
Return to normal with `git checkout main` and a normal deploy.

## Restore the live database (disaster recovery)

```bash
sudo bash /srv/cloud-idps/infrastructure/deployment/restore_db.sh --live <s3-key or file> --yes
```

It stops the service, saves a safety dump of the current database, restores,
restarts and checks `/health/`.

## Useful commands (EC2)

| Task | Command |
|------|---------|
| App logs | `tail -f /var/log/cloud-idps/app.log` |
| Service status | `sudo systemctl status cloud-idps` |
| Edit settings | `sudoedit /etc/cloud-idps/cloud-idps.env && sudo systemctl restart cloud-idps` |
| Django shell | `bash infrastructure/deployment/manage.sh shell` |
| Nginx test/reload | `sudo nginx -t && sudo systemctl reload nginx` |
| Certificate status | `sudo certbot certificates` |
| Next backup | `systemctl list-timers cloud-idps-backup.timer` |

## Cost control (Day 7)

When the project is not being worked on, stop the instance (EC2 → Instance
state → Stop). EBS storage and any Elastic IP still bill while stopped;
CloudWatch log retention is 14 days and S3 lifecycle removes backups after
30 days. After grading, delete the stack in this order: alarms, log groups,
trail, instance, bucket (empty it first), role, budget.
