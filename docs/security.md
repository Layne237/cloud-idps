# Security baseline

This document is a minimum deployment baseline for a student MVP, not a
substitute for a threat model or a security review of the completed application.

## Credentials and secrets

- Never commit AWS access keys, passwords, Django `SECRET_KEY`, tokens, private
  keys, or production `.env` files. `.gitignore` is a convenience, not a
  security control; inspect staged changes before every commit.
- Use an EC2 instance profile for AWS API access. Store application secrets in
  AWS Secrets Manager or Systems Manager Parameter Store (SecureString) when
  appropriate, with narrowly scoped access. Do not put secret values in
  user-data, shell history, source files, or logs.
- Use a unique, unpredictable Django `SECRET_KEY` per environment. Rotate
  exposed credentials immediately; deleting a committed secret does not revoke
  it.
- Restrict private-key file permissions (for example `chmod 600 key.pem`) and
  keep private keys outside the repository and shared folders. Prefer
  Systems Manager Session Manager if the team can operate it securely.

## Network and host

- Allow public inbound traffic only for the chosen web ports (normally TCP 443;
  optionally TCP 80 for HTTP-to-HTTPS redirect).
- Restrict TCP 22 to an approved administrator CIDR, preferably a temporary
  `/32`; never use `0.0.0.0/0` or `::/0` for SSH.
- Do not expose database, Gunicorn, or administrative ports publicly. Bind
  Gunicorn to loopback and use security-group references for private
  application/database communication.
- Keep the OS patched, disable password SSH authentication, and use a
  non-root deployment account with narrowly scoped `sudo`.

## Django and transport

- Set `DEBUG=False`, configure `ALLOWED_HOSTS`, and validate trusted proxy/TLS
  settings only after the domain and TLS termination point are known.
- Require HTTPS for user-facing traffic. Use a valid certificate and configure
  secure session/CSRF cookies and appropriate HSTS only after HTTPS is verified.
- Validate and authorize all requests server-side. Do not treat successful
  Diffie-Hellman key exchange as authentication or as a substitute for an
  authenticated, reviewed cryptographic protocol.
- Keep dependencies pinned/reviewed according to the backend team's process
  and run Django deployment checks before release.

## Logging and monitoring

- Log operational events and security-relevant outcomes, but never log
  credentials, session cookies, private keys, raw secrets, or unnecessary
  sensitive request bodies.
- Restrict access to local and CloudWatch logs; define retention based on
  project needs and cost. Alert on host/application failures and unexpected
  authentication patterns without collecting excess personal data.
- Enable CloudTrail for account activity and protect access to its log storage.
  CloudTrail is an audit trail, not an application intrusion detector.

See [AWS security group guidance](../infrastructure/aws/security-groups.md),
[IAM guidance](../infrastructure/aws/iam.md), and
[monitoring guidance](../infrastructure/aws/monitoring.md).
