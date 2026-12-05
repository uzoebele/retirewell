"""Fast checks with no database or accounts service: the app starts, /health
answers, and bad amounts are rejected up front."""
from fastapi.testclient import TestClient

from app.main import ANNUAL_LIMITS, app

client = TestClient(app)  # no "with": startup (DB connect) is skipped


def test_health_is_ok():
    resp = client.get("/health")
    assert resp.status_code == 200
    assert resp.json() == {"status": "ok"}


def test_rejects_zero_amount():
    resp = client.post("/contributions", json={"account_id": 1, "amount": 0})
    assert resp.status_code == 422


def test_rejects_amount_over_100k():
    resp = client.post("/contributions", json={"account_id": 1, "amount": 100001})
    assert resp.status_code == 422


def test_default_annual_limits():
    # 2026 IRS employee limits, unless ops overrides them with env vars.
    assert ANNUAL_LIMITS == {"401k": 24500, "IRA": 7500, "ROTH_IRA": 7500}
