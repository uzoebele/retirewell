"""Fast checks with no database: the app starts, /health answers, and bad
input is rejected before it gets anywhere near Postgres."""
from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)  # no "with": startup (DB connect) is skipped

VALID = {
    "owner_name": "Ada Obi",
    "email": "ada@example.com",
    "account_type": "401k",
    "birth_year": 1990,
    "annual_salary": 55000,
}


def test_health_is_ok():
    resp = client.get("/health")
    assert resp.status_code == 200
    assert resp.json() == {"status": "ok"}


def test_every_response_carries_a_request_id():
    assert client.get("/health").headers.get("x-request-id")


def test_rejects_bad_email():
    resp = client.post("/accounts", json={**VALID, "email": "not-an-email"})
    assert resp.status_code == 422


def test_rejects_unknown_account_type():
    resp = client.post("/accounts", json={**VALID, "account_type": "SAVINGS"})
    assert resp.status_code == 422


def test_rejects_negative_salary():
    resp = client.post("/accounts", json={**VALID, "annual_salary": -1})
    assert resp.status_code == 422
