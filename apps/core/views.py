"""Core views: health check for load balancers and deploy verification."""

from django.db import connection
from django.http import JsonResponse


def health(request):
    """Report liveness and database reachability.

    GET /health/ -> 200 {"status": "ok",    "database": "ok"}
                 -> 503 {"status": "error", "database": "error"}

    Performs a trivial ``SELECT 1`` to confirm the database is reachable.
    Intentionally exposes no version numbers, settings, or other details.
    """
    db_ok = True
    try:
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
            cursor.fetchone()
    except Exception:
        db_ok = False

    payload = {
        "status": "ok" if db_ok else "error",
        "database": "ok" if db_ok else "error",
    }
    return JsonResponse(payload, status=200 if db_ok else 503)
