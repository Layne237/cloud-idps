# Integration contract

_The agreements that let five members' apps work together without breaking each
other. Every claim below points at the exact code. Last updated 2026-11-10 on
`member1/infra-devops`._

This is the answer to "how do I plug my app into the others?". If you change
something described here, update this file **and** tell the team — these are the
seams.

---

## 1. The `Event` model (owned by M2, read by M3)

- **App label:** `events` · **import path:** `from apps.events.models import Event`
- **Source:** [`apps/events/models.py`](../apps/events/models.py)

| Field | Type | Null/blank | Notes |
|---|---|---|---|
| `timestamp` | `DateTimeField(auto_now_add=True, db_index=True)` | no | set on create |
| `source_ip` | `GenericIPAddressField` | no | **already resolved** via `get_client_ip` before save |
| `event_type` | `CharField(max_length=32, choices=Type)` | no | `request` / `login_failed` / `login_success` |
| `path` | `CharField(max_length=512)` | no | truncate to 512 on write |
| `method` | `CharField(max_length=10)` | no | HTTP verb |
| `status_code` | `PositiveSmallIntegerField` | **yes** | response status |
| `request_id` | `CharField(max_length=64, blank=True)` | blank | correlation id (optional) |
| `metadata` | `JSONField(default=dict, blank=True)` | blank | **never store passwords/tokens** |

`Type` choices ([models.py:6-9](../apps/events/models.py#L6-L9)): `REQUEST="request"`,
`LOGIN_FAILED="login_failed"`, `LOGIN_SUCCESS="login_success"`.
Index: `(source_ip, event_type, timestamp)` ([models.py:22](../apps/events/models.py#L22)).

**Which fields detection reads** ([`apps/detection/rules.py`](../apps/detection/rules.py)):
`source_ip` + `timestamp` (the per-IP time window, [rules.py:38](../apps/detection/rules.py#L38)),
`event_type` (failed-login rule filters `LOGIN_FAILED`, [rules.py:44](../apps/detection/rules.py#L44)),
`path` (probe rule prefix-matches it, [rules.py:79-80](../apps/detection/rules.py#L79-L80)),
and `metadata["username"]` / `id` for alert evidence only ([rules.py:54-55](../apps/detection/rules.py#L54-L55)).
So the fields M3 depends on are **`source_ip`, `timestamp`, `event_type`, `path`** —
M2 must not rename these without telling M3.

## 2. The event-logging middleware (temporary: `demo`, → M2)

- **Source:** [`apps/demo/middleware.py`](../apps/demo/middleware.py) · class
  **`EventLoggerMiddleware`** ([middleware.py:9](../apps/demo/middleware.py#L9))
- **Position:** **LAST** in `MIDDLEWARE` ([config/settings.py:79](../config/settings.py#L79)),
  so it sees the final `response.status_code`.
- **Records** ([middleware.py:18-23](../apps/demo/middleware.py#L18-L23)): one `Event` per
  request with `source_ip`, `event_type` (from `request.idps_event_type`, default
  `REQUEST`), `path` (≤512), `method`, `status_code`, and `metadata` (from
  `request.idps_metadata`). It skips `/static/` and `/idps/` so the dashboard
  doesn't log itself ([middleware.py:15](../apps/demo/middleware.py#L15)). After saving it
  calls `evaluate_ip(ip)` ([middleware.py:24](../apps/demo/middleware.py#L24)).
- **Must NEVER record:** passwords, session cookies, CSRF tokens, `Authorization`
  headers, or any bearer/API token. A view signals an event by setting
  `request.idps_event_type` and a **sanitised** `request.idps_metadata` (see the
  demo login, which stores only `{"username": ...}` — [demo/views.py:21](../apps/demo/views.py#L21)).
  The `Event.metadata` field carries a literal `# never store passwords/tokens`
  reminder ([events/models.py:18](../apps/events/models.py#L18)).

> **M2 hand-off:** replace this middleware with your real collector, keep the same
> contract (set `source_ip` from `get_client_ip`, call `evaluate_ip`, never log
> secrets), then delete the `demo` app and its line in `MIDDLEWARE`.

## 3. The BlockIP middleware (M5)

- **Source:** [`apps/prevention/middleware.py`](../apps/prevention/middleware.py) · class
  **`BlockIPMiddleware`**
- **Position:** **FIRST** in `MIDDLEWARE` ([config/settings.py:69](../config/settings.py#L69)),
  so a blocked IP is rejected with `403` before any other code runs.
- It resolves the IP once, stashes it on `request.client_ip` for the logger to
  reuse ([middleware.py:12-13](../apps/prevention/middleware.py#L12-L13)), and returns
  `HttpResponseForbidden` if `active_block(ip)` is truthy.
- **Allowlist setting:** `IDPS_PREVENTION["ALLOWLIST"]` (list of CIDRs, default
  `["127.0.0.1/32"]` — [config/settings.py:209](../config/settings.py#L209)). Enforced in
  `block_ip` via `is_allowlisted` ([prevention/services.py:33-35,44](../apps/prevention/services.py#L33)):
  allowlisted IPs are never blocked, so add your own admin IP in production.

## 4. URL map (confirmed in [`config/urls.py`](../config/urls.py))

| Path | Serves | Why |
|---|---|---|
| `/site-admin/` | real Django admin ([urls.py:15](../config/urls.py#L15)) | admin moved off the obvious path |
| `/admin/` | **nothing — a trap** | unrouted on purpose; hits feed the path-probing rule (R3). Do **not** route it. |
| `/idps/` | operator dashboard ([urls.py:17](../config/urls.py#L17)) | `include("apps.dashboard.urls")` |
| `/health/` | liveness + DB check ([urls.py:16](../config/urls.py#L16)) | returns 200/503 JSON |
| `/login/`, `/` | demo stand-in ([urls.py:18-19](../config/urls.py#L18-L19)) | temporary; → M2 |

## 5. Client IP — one resolver, used everywhere (M1)

- **The only resolver:** `get_client_ip(request)` in
  [`apps/core/net.py`](../apps/core/net.py). It starts from `REMOTE_ADDR` (the real TCP
  peer) and trusts a forwarded header **only** when that peer is in
  `IDPS_TRUSTED_PROXIES`, reading `IDPS_CLIENT_IP_HEADER` (default
  `HTTP_X_REAL_IP`) and validating it with `ipaddress`
  ([net.py:41-52](../apps/core/net.py#L41-L52)).
- **Rule: every app MUST use it. No raw `REMOTE_ADDR` / `X-Forwarded-For`.**
- **Enforced:** prevention and demo middleware both import it from
  `apps.core.net` ([prevention/middleware.py:4](../apps/prevention/middleware.py#L4),
  [demo/middleware.py:6](../apps/demo/middleware.py#L6)). The old duplicate resolver that
  used to live in `apps/prevention/services.py` (and trusted `X-Forwarded-For`
  from any peer) has been **removed** — detection/prevention/events no longer
  resolve IPs any other way. Detection consumes the already-resolved
  `Event.source_ip`; it never touches request headers.
- Covered by tests: [`tests/test_client_ip.py`](../tests/test_client_ip.py) (spoofed
  XFF ignored, X-Real-IP trusted only behind a proxy, invalid IP rejected) and
  `apps/prevention/tests.py::test_spoofed_ip_from_untrusted_peer_is_ignored`.

## 6. Settings each member owns (`config/settings.py`)

| Setting | Owner | Purpose |
|---|---|---|
| `IDPS_DETECTION` ([settings.py:196](../config/settings.py#L196)) | **M3** | rule thresholds/windows (failed-login, flood, probe) |
| `IDPS_PREVENTION` ([settings.py:205](../config/settings.py#L205)) | **M5** | `BLOCK_MINUTES`, `ALLOWLIST` |
| `IDPS_TRUSTED_PROXIES`, `IDPS_CLIENT_IP_HEADER` ([settings.py:162-164](../config/settings.py#L162-L164)) | **M1** | client-IP trust (do not duplicate in app code) |
| `IDPS_RULES`, `IDPS_ALLOWLIST_IPS` ([settings.py:166-191](../config/settings.py#L166)) | **M1** | foundation rule catalogue / infra allowlist |

All values are env-overridable. Add new keys to your own dict; don't edit another
member's. Client-IP trust is intentionally **not** in `IDPS_PREVENTION` — it lives
with M1 so there is one trust policy.

## 7. The `demo` app is temporary

`apps/demo` (stand-in login at `/login/` + `EventLoggerMiddleware`) exists only so
the attack→detect→block chain runs end-to-end today. **M2 replaces it** with real
authentication (`apps/accounts`) and a real event collector that emits
`login_success` / `login_failed` events (e.g. via Django's `user_logged_in` /
`user_login_failed` signals). When M2's version is in, delete the `demo` app, its
`INSTALLED_APPS` entry, its `MIDDLEWARE` entry, and its `/login/` + `/` routes.

## 8. Branch per member + merge rule

| Member | Role | Branch |
|---|---|---|
| M1 | Infra / DevOps | `member1/infra-devops` |
| M2 | Backend + login | `member2/backend-idps` |
| M3 | Detection | `member3/detection` |
| M4 | Cryptography | `member4/crypto` |
| M5 | Prevention + dashboard | `member5/prevention-dashboard` |

**Workflow:** branch → commit (Conventional Commits) → **PR into `main`** →
**one review** + **green CI** → merge. Pull `main` into your branch daily. Never
commit secrets. See [git-workflow.md](git-workflow.md) and
[team-responsibilities.md](team-responsibilities.md).

## Referenced models (for the two cross-app foreign keys)

- **`Alert`** (`detection`, [models.py](../apps/detection/models.py)): fields
  `created_at, updated_at, source_ip, rule, severity, status, reason, evidence,
  hit_count`. M5 reads these; M3 owns them.
- **`BlockedIP`** (`prevention`, [models.py](../apps/prevention/models.py)): FK
  `alert → "detection.Alert"` (`SET_NULL`), plus `ip, reason, blocked_at,
  expires_at, active, unblocked_at, unblocked_by`.
