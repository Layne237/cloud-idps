"""Blocking logic. Everything else (middleware, dashboard, signal) calls these 3 functions."""
import ipaddress
import logging
from datetime import timedelta

from django.conf import settings
from django.utils import timezone

from apps.core.net import get_client_ip as core_client_ip

from .models import BlockedIP

logger = logging.getLogger("idps.prevention")

DEFAULTS = {
    "BLOCK_MINUTES": {"high": 30, "medium": 15, "low": 5},  # block length per alert severity
    "ALLOWLIST": ["127.0.0.1/32"],   # never block these (your own admin IP!)
    "TRUST_X_FORWARDED_FOR": False,  # True on EC2 behind Nginx
}


def cfg(key):
    return getattr(settings, "IDPS_PREVENTION", {}).get(key, DEFAULTS[key])


def get_client_ip(request):
    """Real client IP, using the project's single trusted-proxy rule.

    Behind Nginx, REMOTE_ADDR is always 127.0.0.1 (Nginx itself). If we used it,
    every visitor would share one IP that is also allowlisted, so nothing could
    ever be blocked on EC2. ``apps.core.net.get_client_ip`` reads the X-Real-IP
    header that Nginx overwrites, but only when the TCP peer is a trusted proxy.

    TRUST_X_FORWARDED_FOR is kept only for local demos (``simulate_attacks.py
    --as``) where attacker and admin share 127.0.0.1. Leave it off on EC2.
    """
    if cfg("TRUST_X_FORWARDED_FOR"):
        fwd = request.META.get("HTTP_X_FORWARDED_FOR")
        if fwd:
            return fwd.split(",")[0].strip()
    return core_client_ip(request) or "0.0.0.0"


def is_allowlisted(ip):
    addr = ipaddress.ip_address(ip)
    return any(addr in ipaddress.ip_network(net, strict=False) for net in cfg("ALLOWLIST"))


def active_block(ip):
    return BlockedIP.objects.filter(ip=ip, active=True, expires_at__gt=timezone.now()).first()


def block_ip(ip, minutes, reason, alert=None):
    """Block ip for `minutes`. If already blocked, extend to the later expiry. Returns the block or None."""
    if is_allowlisted(ip):
        logger.warning("NOT blocking allowlisted %s (%s)", ip, reason)
        return None
    until = timezone.now() + timedelta(minutes=minutes)
    block = active_block(ip)
    if block:
        if until > block.expires_at:
            block.expires_at = until
            block.save(update_fields=["expires_at"])
        return block
    block = BlockedIP.objects.create(ip=ip, reason=reason, alert=alert, expires_at=until)
    logger.warning("BLOCKED %s for %s min: %s", ip, minutes, reason)
    return block


def unblock_ip(ip, user=None):
    """Manual unblock by an admin. Returns how many blocks were lifted."""
    return BlockedIP.objects.filter(ip=ip, active=True, expires_at__gt=timezone.now()).update(
        active=False, unblocked_at=timezone.now(), unblocked_by=user)


def on_alert_raised(sender, alert, **kwargs):
    """Signal handler: detection raised an alert -> block that IP."""
    minutes = cfg("BLOCK_MINUTES").get(alert.severity, 15)
    block_ip(alert.source_ip, minutes, alert.reason, alert=alert)
