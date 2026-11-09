from django.contrib import admin
from django.urls import include, path

from demo import views as demo_views

urlpatterns = [
    path("site-admin/", admin.site.urls),  # NOT /admin/: that path is a trap for the probing rule
    path("idps/", include("dashboard.urls")),
    path("login/", demo_views.login_view),   # Member 2's real login replaces this
    path("", demo_views.home),
]
