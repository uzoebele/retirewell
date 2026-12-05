"""Fast checks with no database: the app starts, /health answers, and bad
allocations are rejected before anything is written."""
from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)  # no "with": startup (DB connect) is skipped


def test_health_is_ok():
    resp = client.get("/health")
    assert resp.status_code == 200
    assert resp.json() == {"status": "ok"}


def test_rejects_allocation_not_adding_to_100():
    body = {"allocations": [{"fund_id": "USLC", "percent": 60}, {"fund_id": "BOND", "percent": 30}]}
    resp = client.put("/allocations/1", json=body)
    assert resp.status_code == 422
    assert "add up to 100" in resp.json()["detail"]


def test_rejects_same_fund_twice():
    body = {"allocations": [{"fund_id": "USLC", "percent": 50}, {"fund_id": "USLC", "percent": 50}]}
    resp = client.put("/allocations/1", json=body)
    assert resp.status_code == 422
    assert "only once" in resp.json()["detail"]


def test_rejects_empty_allocation():
    resp = client.put("/allocations/1", json={"allocations": []})
    assert resp.status_code == 422
