# Testing

## How to run the tests

Tests need `DEBUG=True` and any `SECRET_KEY` in the environment (with
`DEBUG=False` the settings require a real secret key and will refuse to start).

### Windows (PowerShell)

```powershell
$env:DEBUG = "True"; $env:SECRET_KEY = "dev-not-secret"
.\.venv\Scripts\python.exe -m pytest -q
```

### Linux / macOS

```bash
DEBUG=True SECRET_KEY=dev-not-secret .venv/bin/python -m pytest -q
```

## Test configuration

- `pytest.ini` sets `DJANGO_SETTINGS_MODULE=config.settings` and
  `testpaths = tests apps`, so tests under both locations are discovered.
- `pytest-django` provides the `client` fixture and database handling
  (`@pytest.mark.django_db`).

## What is covered today (Member 1 foundation)

| Test file | Verifies |
|-----------|----------|
| `tests/test_health.py` | `/health/` returns 200 and `{"status":"ok","database":"ok"}` |
| `tests/test_client_ip.py` | `get_client_ip` ignores spoofed `X-Forwarded-For`; trusts `X-Real-IP` only behind a trusted proxy; rejects invalid IPs; falls back safely |
| `tests/test_settings_security.py` | With `DEBUG=False` the secure cookie/SSL/HSTS/nosniff/X-Frame flags are enabled; dev mode does not enable them |

Current status: **7 tests passing.**

## Continuous integration

`.github/workflows/ci.yml` runs on every push and pull request against
`ubuntu-latest` with Python 3.12:

1. `pip install -r requirements-dev.txt`
2. `python manage.py check`
3. `python manage.py makemigrations --check --dry-run` (fails on missing migrations)
4. `pytest -q`

CI runs with `DEBUG=True` and a non-secret `SECRET_KEY=ci-only-not-secret`.

## Still to come (Members 2 & 3)

- Detection-rule unit tests (R1-R5: thresholds, windows, firing/not firing).
- Prevention action tests (block/rate-limit lifecycle and expiry).
- Cryptography tests: handshake round-trip, AES-GCM encrypt/decrypt, and an
  explicit anti-replay rejection test.
