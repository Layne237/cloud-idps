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
