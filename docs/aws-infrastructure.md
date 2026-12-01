# AWS infrastructure

One Ubuntu 24.04 EC2 instance in **eu-west-1** runs the whole application;
AWS services around it provide audit, monitoring, backups and cost control.
Everything is reproducible from the repository: account resources with
[`infrastructure/aws/provision.sh`](../infrastructure/aws/provision.sh), the
server with
[`bootstrap-ec2.sh`](../infrastructure/deployment/bootstrap-ec2.sh). Step-by-step
instructions: [deployment.md](deployment.md).

## Diagram

```mermaid
flowchart LR
    subgraph Internet
        U["Users / attack simulator"]
        ADM["Team admin IP"]
    end

    subgraph VPC["Default VPC, eu-west-1"]
        subgraph SG["Security group: 80/443 public, 22 admin /32 only"]
            subgraph EC2["EC2 Ubuntu 24.04 (t3.micro/small, gp3 20 GB encrypted)"]
                NG["Nginx :80 -> :443<br/>TLS (Let's Encrypt)"]
                GU["Gunicorn 127.0.0.1:8000<br/>systemd, user idps"]
                PG[("PostgreSQL 16<br/>127.0.0.1:5432")]
                AG["CloudWatch agent<br/>user cwagent"]
                BK["Backup timer<br/>daily pg_dump"]
                NG --> GU --> PG
                BK --> PG
            end
        end
    end

    U -->|HTTPS| NG
    ADM -->|SSH / SSM| EC2

    subgraph AWS["AWS services"]
        CWL["CloudWatch Logs<br/>/cloud-idps/app, nginx, system"]
        CWM["CloudWatch metrics + 6 alarms"]
        SNS["SNS e-mail"]
        S3[("S3 bucket (private, encrypted, versioned)<br/>backups/ 30 d · cloudtrail/ 90 d")]
        CT["CloudTrail<br/>multi-region, log validation"]
        BUD["AWS Budgets<br/>50/80/100%"]
        IAM["IAM instance role<br/>least privilege"]
    end

    AG -->|logs + mem/disk| CWL
    CWL -->|metric filters| CWM --> SNS
    BK -->|put only, no delete| S3
    CT --> S3
    EC2 -. assumes .-> IAM
    BUD --> SNS
```

## Resources

| Resource | Name | Purpose | Created by |
|----------|------|---------|------------|
| EC2 instance | (your instance) | App server | Console (done) |
| Security group | (your SG) | 80/443 public, 22 from admin /32 | Console; audited by `provision.sh sg-audit` |
| IAM role + instance profile | `cloud-idps-ec2-role` / `cloud-idps-ec2-profile` | SSM, CloudWatch agent, S3 backups | `provision.sh role` |
| S3 bucket | `$BUCKET` | DB backups + CloudTrail logs | `provision.sh bucket` |
| CloudTrail | `cloud-idps-trail` | Audit of AWS API activity | `provision.sh trail` |
| Log groups | `/cloud-idps/app`, `/nginx`, `/system` | Centralised logs, 14-day retention | `provision.sh logs` |
| Metric filters | `CloudIDPS/BlockedIPs`, `CloudIDPS/Nginx5xx` | IDPS activity visible in CloudWatch | `provision.sh logs` |
| SNS topic | `cloud-idps-alerts` | Alarm e-mails | `provision.sh alarms` |
| Alarms | `cloud-idps-*` (6) | CPU, status check, memory, disk, IP blocked, 5xx | `provision.sh alarms` |
| Budget | `cloud-idps-monthly` | Cost alerts | `provision.sh budget` |

## Least privilege, explained

The instance role ([policy](../infrastructure/aws/policies/ec2-instance-policy.json))
can only:

- write logs into log groups whose name starts with `/cloud-idps/`;
- publish metrics in the `CWAgent` namespace;
- put and get objects under `backups/` in the project bucket. It **cannot
  delete** backups, so a compromised server cannot wipe them. Expiry is done by
  the bucket lifecycle rule;
- use Session Manager (`AmazonSSMManagedInstanceCore`).

It cannot read CloudTrail logs, change security groups or IAM, or touch any
other bucket. The IDPS never changes AWS resources automatically: prevention
happens inside the application.

The bucket denies non-TLS requests, blocks all public access and lets only the
`cloud-idps-trail` CloudTrail write to its `cloudtrail/` prefix.

## Network rules

| Port | Source | Why |
|------|--------|-----|
| 443 | 0.0.0.0/0, ::/0 | Application (HTTPS) |
| 80 | 0.0.0.0/0, ::/0 | Redirect to HTTPS + Let's Encrypt challenge |
| 22 | Admin IP /32 | SSH (or close it and use Session Manager) |
| 8000, 5432 | none | Gunicorn and PostgreSQL listen on 127.0.0.1 only |

## Cost note

New AWS accounts (created on or after 15 July 2025) use the Free plan with
credits; t3.micro and t3.small are eligible, and public IPv4 addresses are
billed hourly against the credits. Small extras: two CloudWatch agent metrics
and six alarms, a few cents a month at most and partly within the free tier.
The first CloudTrail copy of management events is free (S3 storage applies).
Budget alerts warn but do not cap spending. Stop the instance when it is idle.
