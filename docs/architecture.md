# Project architecture

## Purpose and status

Cloud IDPS is intended to be a Django application for cloud intrusion
monitoring, secure communication using Diffie-Hellman key exchange, prevention
workflows, and a user dashboard. This document describes the intended
deployment shape, not completed application behavior. The application package,
data model, module contracts, and database are **pending confirmation** with
the team.

## Provisional deployment shape

```text
Users
  |
  | HTTPS (after TLS is configured)
  v
Internet-facing security group: TCP 443 (and optionally 80 for redirect)
  |
  v
Ubuntu 24.04 EC2: Nginx :80/:443
  |
  | loopback only
  v
Gunicorn -> Django application
  |
  +-- detection engine (Member 3; interface pending)
  +-- cryptography module (Member 4; interface pending)
  +-- prevention mechanism and dashboard (Member 5; interfaces pending)
  |
  +-- database (engine, location, and network path pending)
  +-- CloudWatch agent / AWS instance role (optional operational telemetry)
```

The initial MVP should use one EC2 instance and avoid adding managed services
until the application and its availability requirements are known. Do not bind
Gunicorn to a public interface. If the selected database is external, keep it
private and allow database traffic only from the application security group.

## Trust boundaries and responsibilities

- **Browser-to-Nginx:** terminate TLS at Nginx or an explicitly selected AWS
  edge service; do not send user credentials over plain HTTP.
- **Nginx-to-Gunicorn:** use a loopback-only listener on the EC2 host.
- **Application-to-database:** private networking, least privilege, and
  encrypted connections where supported.
- **EC2-to-AWS APIs:** use a narrowly scoped instance profile, not stored access
  keys.
- **Human administration:** SSH from a restricted source IP or use AWS Systems
  Manager where feasible. Do not allow SSH from `0.0.0.0/0`.

## Pending architecture decisions

Confirm the Django package and WSGI module, database engine and ownership,
module interfaces, supported Python version, secret delivery mechanism,
domain/TLS approach, and backup/availability expectations. The deployment
guide intentionally leaves those as configuration inputs rather than guessing.

> **Update (foundation merged):** several of the items above are now fixed —
> Django 5.2 (`config` project, `config.wsgi`), Python 3.12, PostgreSQL 16, and
> secret delivery via a systemd `EnvironmentFile`. See
> [deployment_notes.md](../infrastructure/deployment/deployment_notes.md).

## System architecture diagram

```mermaid
flowchart TB
    subgraph Clients
        U["Users (browser)"]
        SIM["Traffic simulator / agents"]
    end

    U -->|HTTPS 443| NGINX
    SIM -->|HTTPS 443| NGINX

    subgraph EC2["Ubuntu 24.04 EC2 (eu-west-1)"]
        NGINX["Nginx :80 to 443 redirect, TLS term."]
        GUNI["Gunicorn 127.0.0.1:8000"]
        subgraph DJ["Django apps"]
            COLL["security_events (collector)"]
            DET["detection engine (R1-R5)"]
            PREV["prevention (block / rate-limit)"]
            ALE["alerts"]
            DASH["dashboard"]
            CRYP["cryptography_service"]
        end
        NGINX -->|loopback| GUNI --> DJ
    end

    DJ --> PG[("PostgreSQL 16")]

    subgraph AWS["AWS services"]
        CW["CloudWatch (logs/metrics)"]
        CT["CloudTrail (API audit)"]
        S3["S3 (DB backups)"]
    end

    EC2 -. instance role .-> CW
    EC2 -. instance role .-> S3
    AWS_API["AWS APIs"] --> CT
    EC2 -. API calls .-> AWS_API
```

## Event-processing flow

```mermaid
flowchart LR
    EV["Event received"] --> VAL["Validate (schema, auth, client IP)"]
    VAL --> STORE["Store SecurityEvent"]
    STORE --> DET["Detect (evaluate R1-R5 over window)"]
    DET -->|rule fires| ALERT["Raise Alert"]
    DET -->|no match| DASHBOARD
    ALERT --> PREVENT["Prevent (block / rate-limit if auto_prevent)"]
    PREVENT --> RECORD["Record action + reason + expiry"]
    RECORD --> DASHBOARD["Dashboard"]
    ALERT --> DASHBOARD
```

The detection, prevention, alerts, and dashboard apps are **not yet
implemented** (Member 2). The cryptography service (Member 3) secures the
agent-to-collector link; see [cryptography-design.md](cryptography-design.md).
