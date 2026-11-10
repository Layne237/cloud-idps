"""Admin dashboard: events, alerts, blocked IPs + unblock / manual block."""
from datetime import timedelta

from django.contrib import messages
from django.contrib.admin.views.decorators import staff_member_required
from django.shortcuts import redirect, render
from django.utils import timezone
from django.views.decorators.http import require_POST

from apps.detection.models import Alert
from apps.events.models import Event
from apps.prevention.models import BlockedIP
from apps.prevention.services import block_ip, unblock_ip


@staff_member_required(login_url="/login/")
def index(request):
    now = timezone.now()
    last_hour = now - timedelta(hours=1)
    blocks_in_force = BlockedIP.objects.filter(active=True, expires_at__gt=now)
    ctx = {
        "stats": {
            "events_1h": Event.objects.filter(timestamp__gte=last_hour).count(),
            "failed_logins_1h": Event.objects.filter(timestamp__gte=last_hour,
                                                     event_type=Event.Type.LOGIN_FAILED).count(),
            "open_alerts": Alert.objects.filter(status=Alert.Status.OPEN).count(),
            "blocked_now": blocks_in_force.count(),
        },
        "blocks": blocks_in_force,
        "past_blocks": BlockedIP.objects.exclude(pk__in=blocks_in_force)[:10],
        "alerts": Alert.objects.all()[:25],
        "events": Event.objects.all()[:50],
    }
    return render(request, "dashboard/index.html", ctx)


@staff_member_required(login_url="/login/")
@require_POST
def unblock(request):
    ip = request.POST["ip"]
    n = unblock_ip(ip, user=request.user)
    messages.success(request, f"Unblocked {ip}." if n else f"{ip} was not blocked.")
    return redirect("dashboard:index")


@staff_member_required(login_url="/login/")
@require_POST
def manual_block(request):
    ip = request.POST["ip"].strip()
    minutes = int(request.POST.get("minutes") or 15)
    try:
        block = block_ip(ip, minutes, f"Manual block by {request.user.username}")
    except ValueError:
        messages.error(request, f"'{ip}' is not a valid IP address.")
        return redirect("dashboard:index")
    messages.success(request, f"Blocked {ip} for {minutes} min." if block
                     else f"{ip} is on the allowlist and was not blocked.")
    return redirect("dashboard:index")


@staff_member_required(login_url="/login/")
@require_POST
def set_alert_status(request, pk):
    status = request.POST["status"]
    if status in Alert.Status.values:
        Alert.objects.filter(pk=pk).update(status=status)
    return redirect("dashboard:index")
