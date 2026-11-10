from django.urls import path
from . import views

app_name = "dashboard"
urlpatterns = [
    path("", views.index, name="index"),
    path("unblock/", views.unblock, name="unblock"),
    path("block/", views.manual_block, name="block"),
    path("alerts/<int:pk>/status/", views.set_alert_status, name="alert_status"),
]
