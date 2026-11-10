"""Detection engine: runs every rule for an IP and turns findings into Alerts.

Integration points for the team:
  - Member 2 (middleware): after saving an Event, call  detection.engine.evaluate_ip(event.source_ip)
  - Member 5 (prevention): connect to the `alert_raised` signal to block the IP.
"""
import logging
from datetime import timedelta

from django.dispatch import Signal
from django.utils import timezone

from .models import Alert
from .rules import ALL_RULES

logger = logging.getLogger("idps.detection")

# Sent once per NEW alert (not on re-fires). kwargs: alert=<Alert>
alert_raised = Signal()

DEDUP_MINUTES = 10  # same IP + same rule while an alert is open -> update it, don't spam


def evaluate_ip(ip):
    """Run all rules for one IP. Returns list of Alerts created or updated."""
    results = []
    for rule in ALL_RULES:
        finding = rule(ip)
        if finding:
            results.append(_record(ip, finding))
    return results


def _record(ip, f):
    cutoff = timezone.now() - timedelta(minutes=DEDUP_MINUTES)
    existing = (Alert.objects
                .filter(source_ip=ip, rule=f.rule, status=Alert.Status.OPEN,
                        updated_at__gte=cutoff)
                .first())
    if existing:
        existing.evidence = f.evidence
        existing.reason = f.reason
        existing.hit_count += 1
        existing.save(update_fields=["evidence", "reason", "hit_count", "updated_at"])
        return existing

    alert = Alert.objects.create(source_ip=ip, rule=f.rule, severity=f.severity,
                                 reason=f.reason, evidence=f.evidence)
    logger.warning("ALERT %s", alert)
    alert_raised.send(sender=Alert, alert=alert)
    return alert
