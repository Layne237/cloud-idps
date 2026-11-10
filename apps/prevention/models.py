"""A temporary block on one IP. Blocks expire on their own (expires_at)."""
from django.conf import settings
from django.db import models
from django.utils import timezone


class BlockedIP(models.Model):
    ip = models.GenericIPAddressField(db_index=True)
    reason = models.TextField()
    alert = models.ForeignKey("detection.Alert", null=True, blank=True,
                              on_delete=models.SET_NULL, related_name="blocks")
    blocked_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField(db_index=True)
    active = models.BooleanField(default=True)          # False = lifted manually
    unblocked_at = models.DateTimeField(null=True, blank=True)
    unblocked_by = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True,
                                     on_delete=models.SET_NULL)

    class Meta:
        ordering = ["-blocked_at"]

    @property
    def is_in_force(self):
        return self.active and self.expires_at > timezone.now()

    def __str__(self):
        return f"{self.ip} until {self.expires_at:%H:%M:%S}"
