"""Tests for apps.core.net.get_client_ip (anti-spoofing behaviour)."""

from django.test import RequestFactory, override_settings

from apps.core.net import get_client_ip

rf = RequestFactory()

TRUSTED = ["127.0.0.1"]


@override_settings(IDPS_TRUSTED_PROXIES=TRUSTED, IDPS_CLIENT_IP_HEADER="HTTP_X_REAL_IP")
def test_ignores_spoofed_headers_from_direct_client():
    # Peer is NOT a trusted proxy: forwarded headers must be ignored.
    request = rf.get(
        "/",
        REMOTE_ADDR="203.0.113.9",
        HTTP_X_FORWARDED_FOR="1.2.3.4",
        HTTP_X_REAL_IP="5.6.7.8",
    )
    assert get_client_ip(request) == "203.0.113.9"


@override_settings(IDPS_TRUSTED_PROXIES=TRUSTED, IDPS_CLIENT_IP_HEADER="HTTP_X_REAL_IP")
def test_uses_real_ip_only_behind_trusted_proxy():
    # Peer IS the trusted proxy: trust the X-Real-IP it set, ignore XFF.
    request = rf.get(
        "/",
        REMOTE_ADDR="127.0.0.1",
        HTTP_X_REAL_IP="198.51.100.23",
        HTTP_X_FORWARDED_FOR="1.2.3.4",
    )
    assert get_client_ip(request) == "198.51.100.23"


@override_settings(IDPS_TRUSTED_PROXIES=TRUSTED, IDPS_CLIENT_IP_HEADER="HTTP_X_REAL_IP")
def test_rejects_invalid_ip_in_header_and_falls_back():
    # A malformed header value must be rejected, falling back to REMOTE_ADDR.
    request = rf.get(
        "/",
        REMOTE_ADDR="127.0.0.1",
        HTTP_X_REAL_IP="not-an-ip-address",
    )
    assert get_client_ip(request) == "127.0.0.1"


@override_settings(IDPS_TRUSTED_PROXIES=TRUSTED, IDPS_CLIENT_IP_HEADER="HTTP_X_REAL_IP")
def test_missing_header_behind_proxy_falls_back():
    request = rf.get("/", REMOTE_ADDR="127.0.0.1")
    assert get_client_ip(request) == "127.0.0.1"
