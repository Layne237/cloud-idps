"""Event schema (agree this with Member 2 on Day 1 - they own the final version)."""
from django.db import models


class Event(models.Model):
    class Type(models.TextChoices):
        REQUEST = "request", "HTTP request"
        LOGIN_FAILED = "login_failed", "Failed login"
        LOGIN_SUCCESS = "login_success", "Successful login"

    timestamp = models.DateTimeField(auto_now_add=True, db_index=True)
    source_ip = models.GenericIPAddressField()
    event_type = models.CharField(max_length=32, choices=Type.choices)
    path = models.CharField(max_length=512)
    method = models.CharField(max_length=10)
    status_code = models.PositiveSmallIntegerField(null=True, blank=True)
    request_id = models.CharField(max_length=64, blank=True)
    metadata = models.JSONField(default=dict, blank=True)  # never store passwords/tokens

    class Meta:
        ordering = ["-timestamp"]
        indexes = [models.Index(fields=["source_ip", "event_type", "timestamp"])]

    def __str__(self):
        return f"{self.timestamp:%H:%M:%S} {self.source_ip} {self.event_type} {self.method} {self.path}"
