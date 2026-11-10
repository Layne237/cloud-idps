"""Network helpers shared across the project.

The single source of truth for "who is the client?" is ``get_client_ip``.
Detection and prevention must use it rather than reading request headers
directly, so the trust rules below are applied consistently everywhere.
"""

from __future__ import annotations

import ipaddress

from django.conf import settings


def _is_valid_ip(value: str) -> bool:
    """Return True if ``value`` is a syntactically valid IPv4/IPv6 address."""
    try:
        ipaddress.ip_address(value)
    except ValueError:
        return False
    return True


def get_client_ip(request) -> str:
    """Return the client's IP address, resisting spoofing.

    Why this is careful: ``X-Forwarded-For`` / ``X-Real-IP`` are just request
    headers. A client talking directly to us can set them to anything, so
    trusting them blindly would let an attacker forge their source IP and evade
    (or misdirect) the IDPS. We therefore:

    1. Start from ``REMOTE_ADDR`` — the actual TCP peer, which cannot be forged
       at the application layer.
    2. Only if that peer is one of ``IDPS_TRUSTED_PROXIES`` (our own Nginx) do we
       read the real client IP from ``IDPS_CLIENT_IP_HEADER`` (default
       ``HTTP_X_REAL_IP``), which that proxy sets. Nginx is also configured to
       overwrite any client-supplied ``X-Forwarded-For``.
    3. The header value is validated with :mod:`ipaddress`; if it is missing or
       malformed we fall back to ``REMOTE_ADDR`` rather than trust junk.
    """
    remote_addr = (request.META.get("REMOTE_ADDR") or "").strip()

    trusted_proxies = getattr(settings, "IDPS_TRUSTED_PROXIES", [])
    if remote_addr in trusted_proxies:
        header = getattr(settings, "IDPS_CLIENT_IP_HEADER", "HTTP_X_REAL_IP")
        forwarded = (request.META.get(header) or "").strip()
        # A header may contain a comma-separated list; take the first entry.
        candidate = forwarded.split(",")[0].strip()
        if candidate and _is_valid_ip(candidate):
            return candidate

    return remote_addr
