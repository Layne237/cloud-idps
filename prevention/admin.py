from django.contrib import admin
from .models import BlockedIP


@admin.register(BlockedIP)
class BlockedIPAdmin(admin.ModelAdmin):
    list_display = ("ip", "blocked_at", "expires_at", "active", "unblocked_by")
    list_filter = ("active",)
    search_fields = ("ip", "reason")
