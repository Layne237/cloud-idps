"""The 3 detection rules. Each rule looks at recent events for ONE IP and returns a
Finding if the threshold is crossed, else None. Thresholds come from settings so
you can tune them for the demo without touching code."""
from dataclasses import dataclass, field
from datetime import timedelta

from django.conf import settings
from django.utils import timezone

from apps.events.models import Event

DEFAULTS = {
    "FAILED_LOGIN_THRESHOLD": 8,       # failures...
    "FAILED_LOGIN_WINDOW_SEC": 120,    # ...within 2 minutes
    "FLOOD_THRESHOLD": 120,            # more than 120 requests...
    "FLOOD_WINDOW_SEC": 60,            # ...per minute
    "PROBE_THRESHOLD": 5,              # hits on sensitive paths...
    "PROBE_WINDOW_SEC": 300,           # ...within 5 minutes
    "PROBE_PATHS": ["/admin", "/.env", "/wp-login.php", "/wp-admin", "/phpmyadmin",
                    "/.git", "/config.php", "/server-status", "/backup"],
}


def cfg(key):
    return getattr(settings, "IDPS_DETECTION", {}).get(key, DEFAULTS[key])


@dataclass
class Finding:
    rule: str
    severity: str
    reason: str
    evidence: dict = field(default_factory=dict)


def _recent(ip, seconds):
    since = timezone.now() - timedelta(seconds=seconds)
    return Event.objects.filter(source_ip=ip, timestamp__gte=since), since


def failed_login(ip):
    window, limit = cfg("FAILED_LOGIN_WINDOW_SEC"), cfg("FAILED_LOGIN_THRESHOLD")
    qs, since = _recent(ip, window)
    qs = qs.filter(event_type=Event.Type.LOGIN_FAILED)
    count = qs.count()
    if count < limit:
        return None
    return Finding(
        rule="failed_login",
        severity="high",
        reason=f"{count} failed logins from {ip} in the last {window}s (threshold {limit}). Possible brute force.",
        evidence={"count": count, "threshold": limit, "window_sec": window,
                  "since": since.isoformat(),
                  "usernames": sorted({e.metadata.get("username", "?") for e in qs[:50]}),
                  "event_ids": list(qs.values_list("id", flat=True)[:20])},
    )


def request_flood(ip):
    window, limit = cfg("FLOOD_WINDOW_SEC"), cfg("FLOOD_THRESHOLD")
    qs, since = _recent(ip, window)
    count = qs.count()
    if count <= limit:
        return None
    return Finding(
        rule="request_flood",
        severity="medium",
        reason=f"{count} requests from {ip} in the last {window}s (limit {limit}). Possible flooding / DoS.",
        evidence={"count": count, "threshold": limit, "window_sec": window,
                  "since": since.isoformat(),
                  "top_paths": _top_paths(qs)},
    )


def path_probing(ip):
    window, limit = cfg("PROBE_WINDOW_SEC"), cfg("PROBE_THRESHOLD")
    prefixes = cfg("PROBE_PATHS")
    qs, since = _recent(ip, window)
    hits = [p for p in qs.values_list("path", flat=True)
            if any(p.lower().startswith(pre) for pre in prefixes)]
    if len(hits) < limit:
        return None
    return Finding(
        rule="path_probing",
        severity="medium",
        reason=f"{len(hits)} requests to sensitive paths from {ip} in the last {window}s (threshold {limit}). Possible reconnaissance scan.",
        evidence={"count": len(hits), "threshold": limit, "window_sec": window,
                  "since": since.isoformat(),
                  "paths": sorted(set(hits))[:20]},
    )


def _top_paths(qs, n=5):
    from django.db.models import Count
    return list(qs.values("path").annotate(n=Count("id")).order_by("-n")[:n])


ALL_RULES = [failed_login, request_flood, path_probing]
