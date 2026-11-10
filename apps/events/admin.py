from django.contrib import admin
from .models import Event


@admin.register(Event)
class EventAdmin(admin.ModelAdmin):
    list_display = ("timestamp", "source_ip", "event_type", "method", "path", "status_code")
    list_filter = ("event_type",)
    search_fields = ("source_ip", "path")
