"""STAND-IN for Member 2's event-collection middleware, so you can test end to end now.
When Member 2's real version is ready, use theirs and delete this app.
"""
from apps.events.models import Event
from apps.detection.engine import evaluate_ip
from apps.core.net import get_client_ip  # single source of truth for the client IP


class EventLoggerMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        response = self.get_response(request)
        if request.path.startswith(("/static/", "/idps/")):  # don't log the dashboard itself
            return response
        ip = getattr(request, "client_ip", None) or get_client_ip(request)
        Event.objects.create(
            source_ip=ip,
            event_type=getattr(request, "idps_event_type", Event.Type.REQUEST),
            path=request.path[:512], method=request.method, status_code=response.status_code,
            metadata=getattr(request, "idps_metadata", {}),
        )
        evaluate_ip(ip)
        return response
