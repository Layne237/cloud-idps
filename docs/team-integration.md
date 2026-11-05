# Team integration contract

This is a coordination checklist, not an implementation of any team member's
module. All names, interfaces, and settings below remain **pending
confirmation** until the owners agree on them and record the decisions in a
pull request.

## Deliverables required before deployment

| Owner | Required handoff |
|---|---|
| Member 1 — AWS/DevOps | Confirm AWS region, network and access model, deployment host, environment variable delivery, operations runbook, and deployment configuration. |
| Member 2 — Django/backend | Django package name; application directory; supported Python version; dependency/lock file path; WSGI entry point; settings module; database engine, migrations, and backup needs; static/media handling; required environment variables; test and deployment-check commands. |
| Member 3 — detection | Module path; callable/service interface; input and output types; event/error behavior; data retention and performance expectations; tests and safe logging requirements. |
| Member 4 — cryptography | Module path; agreed protocol and key lifecycle; callable/interface and serialization format; peer authentication assumptions; error behavior; test vectors and security review plan. |
| Member 5 — prevention/dashboard | Module path; prevention action interface and authorization/approval rules; dashboard routes and permissions; integration with detection results; failure/rollback behavior; tests. |

## Interface proposal process

Each feature owner should propose a small typed Python interface (or Django
service/API boundary) in a pull request, including:

1. Inputs and outputs, with examples that contain no real secrets or personal
   data.
2. Exceptions/error results and retry/idempotency behavior.
3. Authentication and authorization expectations.
4. Unit/integration tests and any external service requirements.
5. Logging and data-handling constraints.

The team must review and accept these proposals before other modules depend on
them. No module names or callable contracts are assumed by this repository.

## Environment configuration

The backend owner must provide the definitive variable names and whether each
is required. Likely categories, all **pending confirmation**, include:

- Django settings: secret key, debug flag, allowed hosts, trusted origins.
- Database: engine, host/socket, port, database name, user, password or secret
  reference, TLS requirements.
- Integration modules: only the configuration actually needed by each agreed
  interface.
- Operations: log level and any optional monitoring settings.

Provide a sanitized `.env.example` with names and placeholders only. Inject
production values outside Git (prefer an approved secret store/instance role);
never place real values in documentation or Codespaces logs.

## Deployment acceptance checklist

- A clean install succeeds on the agreed Python version using the committed
  dependency file.
- Tests and Django deployment checks pass; migrations are reviewed and applied
  through the agreed release procedure.
- The WSGI module and service command are confirmed by the backend owner.
- Gunicorn listens only on loopback; Nginx serves the confirmed host and TLS
  configuration.
- `DEBUG=False`, allowed hosts are explicit, secrets are not in source, and
  database ports are private.
- Health-check behavior, logs, backups, rollback, and monitoring are documented.

## Pending decisions register

The first integration pull request should resolve: Django package/WSGI path,
Python support policy, requirements file location, database, module interfaces,
environment variable names, migration ownership, health endpoint, deployment
account/service name, domain/TLS, and release/rollback procedure.
