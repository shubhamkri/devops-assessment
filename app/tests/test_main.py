from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_root():
    r = client.get("/")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"


def test_liveness():
    assert client.get("/healthz").status_code == 200


def test_readiness_without_database():
    r = client.get("/readyz")
    assert r.status_code == 200
    assert r.json()["checks"]["database"] is True


def test_info_has_version():
    body = client.get("/api/v1/info").json()
    assert {"version", "environment", "hostname"} <= body.keys()


def test_metrics_exposed():
    client.get("/")
    r = client.get("/metrics")
    assert r.status_code == 200
    assert "http_requests_total" in r.text
    assert "http_request_duration_seconds" in r.text


def test_unknown_route_returns_404():
    assert client.get("/does-not-exist").status_code == 404
