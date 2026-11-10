"""
Django settings for the Cloud IDPS project.

Single settings module driven by environment variables (via django-environ).
Safe defaults for local development; production behaviour is enabled when
DEBUG=False. Never put secrets in this file — read them from the environment.
"""

from pathlib import Path

import environ

BASE_DIR = Path(__file__).resolve().parent.parent

# ---------------------------------------------------------------------------
# Environment
# ---------------------------------------------------------------------------
env = environ.Env()
# Load a local .env if present (never committed). On the server, systemd's
# EnvironmentFile supplies these instead.
env_file = BASE_DIR / ".env"
if env_file.exists():
    env.read_env(str(env_file))

DEBUG = env.bool("DEBUG", default=False)

# SECRET_KEY is mandatory in production. A dev-only fallback is allowed ONLY
# when DEBUG is on; with DEBUG off, a missing SECRET_KEY raises on startup.
if DEBUG:
    SECRET_KEY = env(
        "SECRET_KEY",
        default="django-insecure-dev-key-do-not-use-in-production",
    )
else:
    SECRET_KEY = env("SECRET_KEY")

ALLOWED_HOSTS = env.list("ALLOWED_HOSTS", default=["localhost", "127.0.0.1"])
CSRF_TRUSTED_ORIGINS = env.list("CSRF_TRUSTED_ORIGINS", default=[])

# ---------------------------------------------------------------------------
# Applications
# ---------------------------------------------------------------------------
DJANGO_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
]

# All project apps are registered up front so Members 2 and 3 never need to
# edit INSTALLED_APPS (avoids settings.py merge conflicts).
LOCAL_APPS = [
    "apps.core",                 # health check + shared helpers (M1)
    "apps.accounts",             # authentication / users (M2)
    "apps.security_events",      # event ingestion & storage (M2)
    "apps.detection",            # detection engine / rules (M2)
    "apps.prevention",           # blocking / rate-limiting (M2)
    "apps.alerts",               # alerting (M2)
    "apps.dashboard",            # dashboard UI (M2)
    "apps.cryptography_service", # secure channel / crypto (M3)
]

INSTALLED_APPS = DJANGO_APPS + LOCAL_APPS

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": [BASE_DIR / "templates"],
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
            ],
        },
    },
]

WSGI_APPLICATION = "config.wsgi.application"
ASGI_APPLICATION = "config.asgi.application"

# ---------------------------------------------------------------------------
# Database  (default: local SQLite; production: DATABASE_URL -> PostgreSQL 16)
# ---------------------------------------------------------------------------
DATABASES = {
    "default": env.db(
        "DATABASE_URL",
        default=f"sqlite:///{(BASE_DIR / 'db.sqlite3').as_posix()}",
    )
}

# ---------------------------------------------------------------------------
# Password validation
# ---------------------------------------------------------------------------
AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator"},
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator"},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

# ---------------------------------------------------------------------------
# Internationalization
# ---------------------------------------------------------------------------
LANGUAGE_CODE = "en-us"
TIME_ZONE = "UTC"
USE_I18N = True
USE_TZ = True

# ---------------------------------------------------------------------------
# Static files
# ---------------------------------------------------------------------------
STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"
STATICFILES_DIRS = [BASE_DIR / "static"]

DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

# ---------------------------------------------------------------------------
# Production security (only enforced when DEBUG=False)
# ---------------------------------------------------------------------------
# Trust the proxy's forwarded scheme so Django knows the original request
# was HTTPS even though Gunicorn is plain HTTP on loopback.
SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")

if not DEBUG:
    SECURE_SSL_REDIRECT = env.bool("SECURE_SSL_REDIRECT", default=True)
    SESSION_COOKIE_SECURE = True
    CSRF_COOKIE_SECURE = True
    SESSION_COOKIE_HTTPONLY = True
    SECURE_HSTS_SECONDS = env.int("SECURE_HSTS_SECONDS", default=3600)
    SECURE_HSTS_INCLUDE_SUBDOMAINS = True
    SECURE_HSTS_PRELOAD = True
    SECURE_CONTENT_TYPE_NOSNIFF = True
    X_FRAME_OPTIONS = "DENY"

# ---------------------------------------------------------------------------
# IDPS configuration  (consumed by the detection engine - Member 2)
# All values are env-overridable so thresholds can be tuned per deployment.
# ---------------------------------------------------------------------------
# Header set by the trusted proxy carrying the real client IP (META key form).
IDPS_CLIENT_IP_HEADER = env("IDPS_CLIENT_IP_HEADER", default="HTTP_X_REAL_IP")
# Proxy addresses whose forwarded client-IP header we are willing to trust.
IDPS_TRUSTED_PROXIES = env.list("IDPS_TRUSTED_PROXIES", default=["127.0.0.1"])
# IPs that must never be auto-blocked (e.g. health checkers, office egress).
IDPS_ALLOWLIST_IPS = env.list("IDPS_ALLOWLIST_IPS", default=[])


def _rule(prefix, threshold, window, severity, auto_prevent=None, prevent_seconds=0):
    """Build one rule, allowing per-field env overrides like IDPS_R1_THRESHOLD."""
    return {
        "threshold": env.int(f"{prefix}_THRESHOLD", default=threshold),
        "window_seconds": env.int(f"{prefix}_WINDOW", default=window),
        "severity": env(f"{prefix}_SEVERITY", default=severity),
        "auto_prevent": env(f"{prefix}_AUTO_PREVENT", default=auto_prevent) or None,
        "prevent_seconds": env.int(f"{prefix}_PREVENT_SECONDS", default=prevent_seconds),
    }


IDPS_RULES = {
    # R1: repeated failed logins -> brute force. Block the IP.
    "R1": _rule("IDPS_R1", 8, 120, "high", auto_prevent="block", prevent_seconds=900),
    # R2: request flood -> DoS/abuse. Rate-limit the IP.
    "R2": _rule("IDPS_R2", 120, 60, "medium", auto_prevent="rate_limit", prevent_seconds=300),
    # R3: path probing/scanning. Record only (false-positive prone).
    "R3": _rule("IDPS_R3", 5, 300, "medium"),
    # R4: many authorization denials. Record only.
    "R4": _rule("IDPS_R4", 20, 120, "medium"),
    # R5: unauthorized admin access attempt. Single occurrence is notable.
    "R5": _rule("IDPS_R5", 1, 0, "high"),
}

# ---------------------------------------------------------------------------
# Logging  (stdout; captured by systemd/journald in production)
# Never log secrets, tokens, passwords, or key material.
# ---------------------------------------------------------------------------
LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "formatters": {
        "standard": {
            "format": "%(asctime)s %(levelname)s %(name)s %(message)s",
        },
    },
    "handlers": {
        "console": {
            "class": "logging.StreamHandler",
            "formatter": "standard",
        },
    },
    "root": {
        "handlers": ["console"],
        "level": env("LOG_LEVEL", default="INFO"),
    },
}
