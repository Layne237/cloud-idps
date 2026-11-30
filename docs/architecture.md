# Project architecture

## Deployment shape

The whole system runs on one Ubuntu 24.04 EC2 instance in eu-west-1. Nginx
terminates HTTPS and forwards to Gunicorn/Django on `127.0.0.1:8000`;
PostgreSQL 16 runs on the same host, bound to `127.0.0.1:5432`. Only ports
80 (redirect) and 443 are public. AWS services around the instance provide
logs and alarms (CloudWatch), API audit (CloudTrail), backups (S3) and cost
alerts (Budgets). Details and least-privilege IAM:
[aws-infrastructure.md](aws-infrastructure.md). Runbook:
[deployment.md](deployment.md).

## Trust boundaries

| Boundary | Control |
|----------|---------|
| Internet → Nginx | TLS 1.2/1.3 (Let's Encrypt), HTTP redirected to HTTPS, HSTS, security headers |
| Nginx → Gunicorn | Loopback only. Nginx overwrites `X-Real-IP` and `X-Forwarded-For` with the real peer address |
| Client IP in Django | `apps.core.net.get_client_ip`: header trusted only when the TCP peer is Nginx (`IDPS_TRUSTED_PROXIES`); used by prevention and event logging |
| Django → PostgreSQL | Loopback TCP, dedicated `idps` role owning only `cloud_idps` |
| Secrets | `/etc/cloud-idps/cloud-idps.env`, root:idps 0640, injected by systemd; never in Git |
| Process | Gunicorn runs as `idps`, cannot modify its code; systemd sandbox (`ProtectSystem=strict`, `NoNewPrivileges`, …) |
| EC2 → AWS APIs | Instance role: logs to `/cloud-idps/*`, `CWAgent` metrics, S3 `backups/` put/get (no delete), SSM |
| Humans → host | SSH from the admin /32 only, or Session Manager |
| Collector → server | Authenticated X25519 + HKDF + AES-GCM over HTTPS (Member 3, [cryptography-design.md](cryptography-design.md)) |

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

    DJ --> PG[("PostgreSQL 16 127.0.0.1:5432")]

    subgraph AWS["AWS services"]
        CW["CloudWatch logs, metrics, alarms"]
        SNS["SNS e-mail"]
        CT["CloudTrail (API audit)"]
        S3["S3 (DB backups + trail logs)"]
    end

    EC2 -. "CloudWatch agent (instance role)" .-> CW
    CW --> SNS
    EC2 -. "daily pg_dump (put only)" .-> S3
    CT --> S3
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

Detection (R1–R3 implemented), prevention and the dashboard are implemented
and tested; the `demo` middleware stands in for Member 2's collector until it
lands. The cryptography service (Member 3) will secure the agent-to-collector
link; see [cryptography-design.md](cryptography-design.md).
