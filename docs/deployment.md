# Deployment guide

This guide separates development from production: Codespaces is the team's
development environment; Ubuntu 24.04 EC2 is a separate production-like host.
No AWS resources are provisioned by this guide or repository scripts.

## Readiness gates

Do not begin deployment until the team confirms the AWS account/region and
budget, Django package and WSGI entry point, dependency-file location, supported
Python version, database, required environment variables, secrets delivery,
domain/TLS, service account, health checks, and rollback plan. See
[team integration](team-integration.md).

## Proposed sequence

1. **Approve cost and access:** configure a budget alert; select an approved
   AWS region and SSO profile; verify `aws sts get-caller-identity`.
2. **Prepare network and IAM:** follow
   [EC2 setup](../infrastructure/aws/ec2-setup.md),
   [security groups](../infrastructure/aws/security-groups.md), and
   [IAM](../infrastructure/aws/iam.md). Prefer Session Manager; keep SSH
   restricted.
3. **Launch only after approval:** use Ubuntu Server 24.04 LTS, encrypted EBS,
   the approved security group, and an instance profile. These resources may
   incur charges.
4. **Prepare EC2:** from an SSH or Session Manager shell on the EC2 host, run
   the reviewed [Ubuntu setup script](../infrastructure/deployment/setup-ubuntu.sh)
   with explicit project directory and Linux owner. Do not run it in Codespaces.
5. **Deploy application code:** use the team-approved Git checkout/release
   process on EC2. Do not put credentials in the checkout or command line.
6. **Prepare Python:** run `setup-python.sh` on EC2 with the confirmed
   application directory and, only when verified, the explicit requirements
   path. Validate Python 3.12 support in the app and dependencies before
   enforcing it.
7. **Configure Django and Gunicorn:** the backend owner supplies production
   settings, WSGI module, service definition, database/migration procedure,
   and secret names. Use `DEBUG=False`; inject secrets from an approved secret
   store/secure host mechanism. Bind Gunicorn to loopback only.
8. **Configure Nginx and TLS:** replace placeholders in the example, validate
   with `nginx -t`, configure a valid certificate, and test HTTP-to-HTTPS
   behavior before public use.
9. **Run checks and release:** run the backend's tests and deployment checks;
   apply migrations only under the agreed release procedure. The deployment
   template's `deploy.sh` runs a Django deploy check and restarts a pre-existing
   service; it does not migrate or fetch code.
10. **Observe and recover:** configure CloudWatch and CloudTrail per
    [monitoring guidance](../infrastructure/aws/monitoring.md), test alerts,
    document backup/rollback, and verify application health.

## Command locations and safety

- **Codespaces terminal:** AWS CLI SSO/profile and read-only account/resource
  inspection. Never assume Codespaces is the EC2 server.
- **EC2 shell:** reviewed host preparation, virtual environment setup, and
  deployment commands. Connect through Session Manager or restricted SSH.
- **AWS Console/CLI provisioning:** only after explicit team approval. Launch,
  networking, storage, logging, and public addresses can create charges.

Never paste private keys or secret values into commands, chat, logs, or Git.
Commands with replacement placeholders are examples and must be adapted and
reviewed before use.
