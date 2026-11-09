from django.contrib import admin
from .models import Alert


@admin.register(Alert)
class AlertAdmin(admin.ModelAdmin):
    list_display = ("created_at", "severity", "rule", "source_ip", "hit_count", "status")
    list_filter = ("severity", "rule", "status")
    search_fields = ("source_ip", "reason")
