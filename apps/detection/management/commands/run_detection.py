"""Scan all IPs seen recently. Useful as a cron backup or for the demo:
    python manage.py run_detection
"""
from datetime import timedelta

from django.core.management.base import BaseCommand
from django.utils import timezone

from apps.events.models import Event
from apps.detection.engine import evaluate_ip


class Command(BaseCommand):
    help = "Run detection rules over every IP seen in the last N minutes"

    def add_arguments(self, parser):
        parser.add_argument("--minutes", type=int, default=5)

    def handle(self, *args, minutes, **kw):
        since = timezone.now() - timedelta(minutes=minutes)
        ips = Event.objects.filter(timestamp__gte=since).values_list("source_ip", flat=True).distinct()
        total = 0
        for ip in ips:
            for alert in evaluate_ip(ip):
                total += 1
                self.stdout.write(self.style.WARNING(f"{alert}  x{alert.hit_count}  {alert.reason}"))
        self.stdout.write(self.style.SUCCESS(f"Scanned {len(ips)} IP(s), {total} alert(s)."))
