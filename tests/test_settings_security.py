"""Verify that production security settings activate when DEBUG=False.

We load config/settings.py as a standalone module with a controlled environment
so we can assert on the DEBUG=False branch without disturbing the settings that
pytest-django has already configured for the rest of the suite.
"""

import importlib.util
from pathlib import Path

SETTINGS_PATH = Path(__file__).resolve().parent.parent / "config" / "settings.py"


def _load_settings(monkeypatch, **environ):
    for key, value in environ.items():
        monkeypatch.setenv(key, value)
    spec = importlib.util.spec_from_file_location(
        "config_settings_under_test", SETTINGS_PATH
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def test_secure_flags_enabled_when_debug_false(monkeypatch):
    settings = _load_settings(
        monkeypatch,
        DEBUG="False",
        SECRET_KEY="x" * 50,
        SECURE_HSTS_SECONDS="3600",
    )

    assert settings.DEBUG is False
    assert settings.SECURE_SSL_REDIRECT is True
    assert settings.SESSION_COOKIE_SECURE is True
    assert settings.CSRF_COOKIE_SECURE is True
    assert settings.SESSION_COOKIE_HTTPONLY is True
    assert settings.SECURE_CONTENT_TYPE_NOSNIFF is True
    assert settings.X_FRAME_OPTIONS == "DENY"
    assert settings.SECURE_HSTS_SECONDS == 3600
    assert settings.SECURE_PROXY_SSL_HEADER == ("HTTP_X_FORWARDED_PROTO", "https")
    # Loopback health checks must not be redirected to HTTPS.
    assert settings.SECURE_REDIRECT_EXEMPT == [r"^health/$"]


def test_dev_defaults_when_debug_true(monkeypatch):
    settings = _load_settings(monkeypatch, DEBUG="True")

    assert settings.DEBUG is True
    # A dev SECRET_KEY fallback is allowed only when DEBUG is on.
    assert settings.SECRET_KEY
    # Production-only hardening must NOT be set in debug mode.
    assert not hasattr(settings, "SECURE_SSL_REDIRECT")
    assert not hasattr(settings, "SESSION_COOKIE_SECURE")
