"""Root URL configuration for Cloud IDPS.

Currently exposes the Django admin and the health endpoint. Feature apps
(Members 2 and 3) add their own routes here via ``include()`` as they land.
"""

from django.contrib import admin
from django.urls import path

from apps.core.views import health

urlpatterns = [
    path("admin/", admin.site.urls),
    path("health/", health, name="health"),
]
