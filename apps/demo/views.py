"""STAND-IN login page (Member 2 owns the real one). Shows how a view tags a failed login."""
from django.contrib.auth import authenticate, login
from django.http import HttpResponse
from django.shortcuts import redirect, render
from django.views.decorators.csrf import csrf_exempt

from apps.events.models import Event


def home(request):
    return HttpResponse("Protected demo app is up.\n", content_type="text/plain")


@csrf_exempt  # demo only, so the simulator can POST without a CSRF token
def login_view(request):
    error = None
    if request.method == "POST":
        username = request.POST.get("username", "")
        user = authenticate(request, username=username, password=request.POST.get("password", ""))
        # Tell the event logger what happened. NEVER store the password.
        request.idps_metadata = {"username": username[:150]}
        if user:
            request.idps_event_type = Event.Type.LOGIN_SUCCESS
            login(request, user)
            return redirect("/idps/")
        request.idps_event_type = Event.Type.LOGIN_FAILED
        error = "Invalid credentials"
    return render(request, "demo/login.html", {"error": error}, status=401 if error else 200)
