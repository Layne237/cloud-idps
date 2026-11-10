"""Alert = an incident raised by a detection rule. Member 5 (prevention) reads these."""
from django.db import models


class Alert(models.Model):
    class Severity(models.TextChoices):
        LOW = "low", "Low"
        MEDIUM = "medium", "Medium"
        HIGH = "high", "High"

    class Status(models.TextChoices):
        OPEN = "open", "Open"
        ACKNOWLEDGED = "acknowledged", "Acknowledged"
        RESOLVED = "resolved", "Resolved"

    created_at = models.DateTimeField(auto_now_add=True, db_index=True)
    updated_at = models.DateTimeField(auto_now=True)
    source_ip = models.GenericIPAddressField(db_index=True)
    rule = models.CharField(max_length=64)          # e.g. "failed_login"
    severity = models.CharField(max_length=10, choices=Severity.choices)
    status = models.CharField(max_length=16, choices=Status.choices, default=Status.OPEN)
    reason = models.TextField()                     # human-readable explanation
    evidence = models.JSONField(default=dict)       # counts, window, sample paths, event ids
    hit_count = models.PositiveIntegerField(default=1)  # times the rule re-fired on this incident

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return f"[{self.severity.upper()}] {self.rule} from {self.source_ip}"
