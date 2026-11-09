# Settings for the detection + prevention + dashboard part.
# In the team project, merge INSTALLED_APPS, MIDDLEWARE and the IDPS_* dicts into Member 2's settings.
import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
SECRET_KEY = "dev-only-change-me"
DEBUG = True
ALLOWED_HOSTS = ["*"]

INSTALLED_APPS = [
    "django.contrib.admin", "django.contrib.auth", "django.contrib.contenttypes",
    "django.contrib.sessions", "django.contrib.messages", "django.contrib.staticfiles",
    "events",       # Event model (Member 2 may own the final version)
    "detection",    # Member 3: rules + alerts
    "prevention",   # Member 5: blocking
    "dashboard",    # Member 5: admin dashboard
    "demo",         # stand-in for Member 2's login + logger; remove when theirs is ready
]

MIDDLEWARE = [
    "prevention.middleware.BlockIPMiddleware",   # FIRST: reject blocked IPs early
    "django.middleware.security.SecurityMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "demo.middleware.EventLoggerMiddleware",     # replace with Member 2's logger
]

ROOT_URLCONF = "config.urls"
TEMPLATES = [{
    "BACKEND": "django.template.backends.django.DjangoTemplates", "DIRS": [], "APP_DIRS": True,
    "OPTIONS": {"context_processors": [
        "django.template.context_processors.request",
        "django.contrib.auth.context_processors.auth",
        "django.contrib.messages.context_processors.messages"]},
}]
DATABASES = {"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": BASE_DIR / "db.sqlite3"}}
USE_TZ = True
TIME_ZONE = "Africa/Douala"
STATIC_URL = "static/"
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

# ---- Detection thresholds (lower them for a quicker live demo) ----
IDPS_DETECTION = {
    "FAILED_LOGIN_THRESHOLD": 8,
    "FAILED_LOGIN_WINDOW_SEC": 120,
    "FLOOD_THRESHOLD": 120,
    "FLOOD_WINDOW_SEC": 60,
    "PROBE_THRESHOLD": 5,
    "PROBE_WINDOW_SEC": 300,
}

# ---- Prevention ----
IDPS_PREVENTION = {
    "BLOCK_MINUTES": {"high": 30, "medium": 15, "low": 5},
    "ALLOWLIST": ["127.0.0.1/32"],       # add your admin/home IP so you never lock yourself out
    # True on EC2 behind Nginx (Nginx MUST overwrite the header: proxy_set_header X-Forwarded-For $remote_addr;)
    # or locally with IDPS_TRUST_XFF=1 so the simulator's --as option works.
    "TRUST_X_FORWARDED_FOR": os.environ.get("IDPS_TRUST_XFF") == "1",
}

LOGGING = {"version": 1, "handlers": {"console": {"class": "logging.StreamHandler"}},
           "loggers": {"idps": {"handlers": ["console"], "level": "WARNING"}}}
