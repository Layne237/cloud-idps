from django.apps import AppConfig


class PreventionConfig(AppConfig):
    name = "apps.prevention"
    default_auto_field = "django.db.models.BigAutoField"

    def ready(self):
        # This line is the link between detection (your Member 3 part) and prevention.
        from apps.detection.engine import alert_raised
        from .services import on_alert_raised
        alert_raised.connect(on_alert_raised, dispatch_uid="idps_block_on_alert")
