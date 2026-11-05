# Security groups

Security groups are stateful allow-lists. Associate only the intended group
with the application instance and review both ingress and egress rules. Do not
create rules until the owner has approved the account, region, VPC, and source
addresses.

## Internet-facing Nginx instance

| Direction | Protocol/port | Source/destination | Guidance |
|---|---|---|---|
| Inbound | TCP 443 | `0.0.0.0/0` and `::/0` only when serving a public HTTPS site | Required for a public website; install a valid certificate first. |
| Inbound | TCP 80 | `0.0.0.0/0` and `::/0` only if redirecting HTTP to HTTPS or issuing certificates | Optional; do not serve sensitive content over HTTP. |
| Inbound | TCP 22 | Approved administrator public CIDR `/32` only | Prefer Session Manager and omit SSH ingress when feasible. Never use all-address ranges. |
| Inbound | Gunicorn port | None | Gunicorn must bind to loopback; never add a public rule. |
| Inbound | Database port | None on this group | If using a separate private database, allow its port from the app group only. |
| Outbound | Required egress | As restricted as the application can safely support | Default allow-all egress is convenient but broad; restrict deliberately without breaking updates, SSM, DNS, or approved integrations. |

Use separate security groups for separate roles rather than opening database
ports on the web group. Security-group references are preferable to broad
private CIDRs for east-west access. A public subnet and public IPv4 address do
not require unrestricted inbound access; the security group remains the
instance's network firewall.

## Review checklist

- SSH is absent or limited to an explicitly approved `/32`.
- No `0.0.0.0/0` or `::/0` rule exists for SSH, database, Gunicorn, or admin
  ports.
- Only intended web ports are publicly reachable.
- The database is private and accepts traffic only from the application tier.
- Egress has been reviewed for package updates, SSM, DNS, and application
  dependencies.
- Rules are tagged/documented with owner and purpose; stale rules are removed
  after approval.

Do not paste actual public IPs, account IDs, or security-group identifiers into
tracked documentation. See [the security baseline](../../docs/security.md).
