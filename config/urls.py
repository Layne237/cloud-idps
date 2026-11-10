"""Root URL configuration for Cloud IDPS.

Design note: the Django admin is served at /site-admin/, NOT /admin/. The
/admin/ path is deliberately left unrouted so that scans hitting it are counted
by the path-probing detection rule (it is a trap, not a real endpoint).
"""

from django.contrib import admin
from django.urls import include, path

from apps.core.views import health
from apps.demo import views as demo_views

urlpatterns = [
    path("site-admin/", admin.site.urls),          # real admin (/admin/ is a probe trap)
    path("health/", health, name="health"),        # liveness + DB check
    path("idps/", include("apps.dashboard.urls")),  # operator dashboard
    path("login/", demo_views.login_view),          # stand-in login (replace with M2's)
    path("", demo_views.home),
]
