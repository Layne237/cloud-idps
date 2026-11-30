"""Tests for the /health/ endpoint."""

import pytest
from django.test import override_settings


@pytest.mark.django_db
def test_health_returns_200_and_ok_json(client):
    response = client.get("/health/")
    assert response.status_code == 200
    assert response["Content-Type"] == "application/json"
    data = response.json()
    assert data == {"status": "ok", "database": "ok"}


@pytest.mark.django_db
@override_settings(SECURE_SSL_REDIRECT=True, SECURE_REDIRECT_EXEMPT=[r"^health/$"])
def test_health_not_redirected_on_loopback_http(client):
    # deploy.sh and the bootstrap curl http://127.0.0.1:8000/health/ directly.
    response = client.get("/health/", REMOTE_ADDR="127.0.0.1")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"
    # Every other path is still forced to HTTPS.
    assert client.get("/", REMOTE_ADDR="127.0.0.1").status_code == 301
