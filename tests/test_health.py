"""Tests for the /health/ endpoint."""

import pytest


@pytest.mark.django_db
def test_health_returns_200_and_ok_json(client):
    response = client.get("/health/")
    assert response.status_code == 200
    assert response["Content-Type"] == "application/json"
    data = response.json()
    assert data == {"status": "ok", "database": "ok"}
