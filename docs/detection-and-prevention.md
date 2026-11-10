# Detection & prevention rules

> **STATUS: DESIGN / PARTIAL.** The rule thresholds below are defined as
> env-overridable defaults in `config/settings.py` (`IDPS_RULES`). The detection
> engine that evaluates them is owned by Member 2 and is **not yet implemented**.

This is an **application-level** IDPS: it reasons about authenticated
application events (logins, requests, admin access) recorded by the Django app —
not raw network packets.

## How events flow

`event → validate → store → detect → alert → prevent → record → dashboard`

Every security-relevant action produces a `SecurityEvent` (Member 2's model).
The detection engine evaluates the rules below over recent events for a given
actor/IP within a time window. When a rule fires it raises an **Alert** and, if
the rule has `auto_prevent`, triggers a **prevention** action (block / rate-limit)
recorded with its reason and expiry.

## Client IP

Detection keys on the **real** client IP. The app derives it via
`apps.core.net.get_client_ip`, which only trusts the `X-Real-IP` header when the
request actually comes from a proxy in `IDPS_TRUSTED_PROXIES`. A raw
`X-Forwarded-For` from the client is never trusted (Nginx overwrites it too).

## Rules R1–R5

| ID | What it detects | Why suspicious | Data needed | Threshold (default) | Severity | Auto-action |
|----|-----------------|----------------|-------------|---------------------|----------|-------------|
| **R1** | Repeated failed logins from one IP | Credential brute-force / stuffing | Failed-auth events (IP, time) | 8 failures / 120 s | high | **block** 900 s |
| **R2** | Request flood from one IP | DoS / scraping / abuse | Request-count events (IP, time) | 120 requests / 60 s | medium | **rate-limit** 300 s |
| **R3** | Path probing / scanning | Enumerating hidden endpoints | 404/denied-path events (IP, path, time) | 5 distinct probes / 300 s | medium | record (no auto-block) |
| **R4** | Many authorization denials | Privilege probing / forced browsing | 403/permission-denied events (IP, time) | 20 denials / 120 s | medium | record (no auto-block) |
| **R5** | Unauthorized admin access attempt | Targeting the admin surface | Access-to-`/admin/` by non-staff / unauthenticated | 1 occurrence | high | record + alert |

Defaults live in `IDPS_RULES` in `config/settings.py`. Each rule has
`threshold`, `window_seconds`, `severity`, and (where applicable) `auto_prevent`
and `prevent_seconds`, all overridable via environment variables so thresholds
can be tuned per deployment without code changes.

## Prevention actions

- **block** — reject requests from the offending IP for `prevent_seconds`
  (returns 403), unless the IP is in `IDPS_ALLOWLIST_IPS`.
- **rate-limit** — throttle the IP to a reduced request rate for
  `prevent_seconds`.
- **record-only** — raise an alert and store the finding, but take no automatic
  blocking action (used where false positives would be disruptive).

Every prevention action is stored with its rule id, target IP, reason, created
time, and expiry so it is auditable and can be lifted.

## False-positive safety

- `IDPS_ALLOWLIST_IPS` is never auto-blocked (health checkers, office egress).
- Windows and thresholds are tunable per environment via settings/env vars.
- R3 and R4 are record-only by default because legitimate clients can trip them.
