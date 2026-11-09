"""Rejects requests from blocked IPs with 403. Put it FIRST in MIDDLEWARE."""
from django.http import HttpResponseForbidden

from .services import active_block, get_client_ip


class BlockIPMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        ip = get_client_ip(request)
        request.client_ip = ip  # reused by the event logger
        block = active_block(ip)
        if block:
            return HttpResponseForbidden(
                f"Access denied: your IP {ip} is temporarily blocked until "
                f"{block.expires_at:%Y-%m-%d %H:%M:%S} UTC.\n", content_type="text/plain")
        return self.get_response(request)
