# Cloud IDPS

Cloud IDPS is a student project to build a Django-based cloud intrusion detection
and prevention system. The planned system combines intrusion monitoring,
Diffie-Hellman key exchange for secure communication, prevention workflows, and
a dashboard.

> **Project status:** infrastructure and integration guidance are being prepared.
> The Django application and team-owned feature modules have not yet been added.
> Names, interfaces, settings, and deployment values that require team decisions
> are explicitly marked as pending confirmation.

## Repository layout

```text
.
├── .github/                 # Contribution and pull request guidance
├── docs/                     # Architecture, security, integration, deployment
├── infrastructure/
│   ├── aws/                  # AWS setup and operations guidance
│   ├── deployment/           # Ubuntu and application deployment templates
│   └── nginx/                # Example reverse-proxy configuration
├── scripts/                  # Repository-level helper documentation
└── README.md
```

## Getting started

1. Read [the architecture overview](docs/architecture.md) and
   [team integration guide](docs/team-integration.md).
2. Coordinate the Django package name, supported Python version, requirements
   file, database, and application entry points with the backend developer.
3. Use a feature branch and submit a pull request; see
   [the contribution guide](.github/CONTRIBUTING.md).
4. Follow [the deployment guide](docs/deployment.md) only after the application
   and its deployment settings have been confirmed.

The infrastructure scripts are templates. Review their prerequisites and
configuration before running them on an Ubuntu EC2 host. They are not intended
to run in Codespaces, and they do not create AWS resources.

## Security

Never commit credentials, private keys, `.env` files, or Django
`SECRET_KEY` values. Use an instance role for AWS access, restrict SSH to an
approved source address, and put the application behind HTTPS before exposing it
to users. See [the security guide](docs/security.md) and
[AWS IAM guidance](infrastructure/aws/iam.md).

## AWS cost and account safety

This repository does not create AWS resources. EC2 instances, public IPv4
addresses, EBS volumes, data transfer, CloudWatch ingestion/retention, and
optional NAT gateways can incur charges. Set an AWS Budget alert and review
current regional pricing before provisioning anything.
