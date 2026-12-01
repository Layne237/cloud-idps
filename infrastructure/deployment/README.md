# Deployment scripts

Run order and context: [docs/deployment.md](../../docs/deployment.md).
Fixed values (paths, users, ports): [deployment_notes.md](deployment_notes.md).

| Script | Runs on | Purpose |
|--------|---------|---------|
| `bootstrap-ec2.sh` | EC2 (sudo) | First-time, idempotent setup to HTTPS: packages, PostgreSQL, env file, venv, migrations, systemd, Nginx, Let's Encrypt |
| `deploy.sh` | EC2 (ubuntu) | Routine deploy from `main`; `SKIP_PULL=1` for rollback |
| `manage.sh` | EC2 (ubuntu) | Any `manage.py` command as `idps` with the production env |
| `backup_db.sh` | EC2 (root, via timer) | pg_dump → integrity check → S3 |
| `install-backup-timer.sh` | EC2 (sudo) | Installs the daily backup timer, runs a first backup |
| `restore_db.sh` | EC2 (sudo) | `--test` restore into a scratch DB (evidence) or `--live` disaster recovery |
| `verify-deployment.sh` | Laptop (`remote`) / EC2 (`host`) | PASS/FAIL evidence for T-12, T-13, T-14 and the security checklist |
| `setup-ubuntu.sh`, `setup-python.sh` | — | Earlier manual steps, superseded by `bootstrap-ec2.sh`; kept for reference |

All scripts pass `shellcheck` in CI. None of them print secrets.
