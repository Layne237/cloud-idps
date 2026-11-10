# Cloud IDPS – Detection, Prevention & Dashboard (Duval: Members 3 + 5)

## The chain, and where each folder sits

```
Request arrives
  -> prevention/middleware.py   Blocked IP?  -> 403, stop here            (YOU, Member 5)
  -> Django view runs (login etc.)                                         (Member 2)
  -> demo/middleware.py         Save an Event, then call evaluate_ip(ip)   (Member 2's job; stand-in here)
  -> detection/rules.py         3 rules check recent Events for that IP    (YOU, Member 3)
  -> detection/engine.py        Rule fired -> create Alert -> alert_raised signal (YOU, Member 3)
  -> prevention/services.py     Signal received -> BlockedIP for N minutes (YOU, Member 5)
  -> dashboard/                 Admin sees events, alerts, blocks; can unblock (YOU, Member 5)
```

## Folders
| Folder | Owner | What it does |
|---|---|---|
| `events/` | Member 2 (draft) | Event table: IP, path, method, status, type |
| `detection/` | **you** | `rules.py` (3 rules), `engine.py` (alerts + dedup), `models.py` (Alert) |
| `prevention/` | **you** | `BlockedIP` table, blocking middleware, block/unblock, auto-expiry |
| `dashboard/` | **you** | `/idps/` page: stats, blocked IPs, alerts, events, unblock/block buttons |
| `demo/` | stand-in | Fake login + event logger so you can test now. Delete when Member 2's is ready |
| `simulate_attacks.py` | **you** (testing) | Sends probe / brute force / flood attacks |

## Run locally
```bash
pip install "django>=5,<6" requests
python manage.py migrate
python manage.py createsuperuser
python manage.py runserver   # 127.0.0.1 is a trusted proxy by default, so --as works
```
Second terminal:
```bash
python simulate_attacks.py http://localhost:8000 probe      --as 10.0.0.66
python simulate_attacks.py http://localhost:8000 bruteforce --as 10.0.0.77
python simulate_attacks.py http://localhost:8000 flood      --as 10.0.0.88
```
Dashboard: log in at http://localhost:8000/site-admin/ then open http://localhost:8000/idps/

Why `--as`? Locally, the attacker and you are both 127.0.0.1 (allowlisted, never blocked).
`--as` fakes a different IP via the X-Real-IP header, which the app trusts only because the
request's real peer (127.0.0.1) is in `IDPS_TRUSTED_PROXIES`. On EC2 the attacker has a real IP, so drop `--as`.

## Tests
```bash
python manage.py test        # 20 tests: rules, dedup, blocking, expiry, unblock, dashboard, end-to-end
```

## Merging into the team project
1. Copy `detection/`, `prevention/`, `dashboard/` (and `events/` unless Member 2 has their own).
2. Add them to INSTALLED_APPS. Put `prevention.middleware.BlockIPMiddleware` FIRST in MIDDLEWARE.
3. Copy the `IDPS_DETECTION` and `IDPS_PREVENTION` dicts into settings.
4. Add `path("idps/", include("dashboard.urls"))` to urls.py.
5. Member 2's logger must call `evaluate_ip(ip)` after saving each Event (see `demo/middleware.py`).
6. Do NOT serve Django admin at `/admin/`: that path is a trap for the probing rule.

## On EC2 (with Member 1)
- The app reads the client IP from `X-Real-IP` (see `apps.core.net.get_client_ip`), trusted only
  because Nginx's address is in `IDPS_TRUSTED_PROXIES`. In Nginx: `proxy_set_header X-Real-IP $remote_addr;`
  and overwrite any client-supplied `X-Forwarded-For` so attackers can't fake their IP and dodge blocks.
- Add your own public IP to `ALLOWLIST` so you can't lock yourself out.
