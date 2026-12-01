"""projections service: stateless aggregator.

Fans out to accounts, contributions and portfolio *in parallel*, then runs the
math. If portfolio is down it degrades gracefully (uses a default return)
instead of failing the whole request.
"""
import asyncio
import os
from datetime import date

import httpx
from fastapi import FastAPI, HTTPException, Query, Request

from app.calculator import project
from app.obs import add_request_logging, setup_logging

log = setup_logging()

ACCOUNTS_URL = os.getenv("ACCOUNTS_URL", "http://accounts:8000")
CONTRIBUTIONS_URL = os.getenv("CONTRIBUTIONS_URL", "http://contributions:8000")
PORTFOLIO_URL = os.getenv("PORTFOLIO_URL", "http://portfolio:8000")
DEFAULT_RETURN = float(os.getenv("DEFAULT_RETURN", "0.05"))
TIMEOUT = httpx.Timeout(2.0)

app = FastAPI(title="projections")
add_request_logging(app, log)


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/ready")
def ready():
    # No database. Ready as soon as the process is up; dependencies are
    # handled per request so one slow service can't take this one out.
    return {"status": "ready"}


@app.get("/projections/{account_id}")
async def projection(
    account_id: int,
    request: Request,
    retirement_age: int = Query(65, ge=50, le=80),
    monthly_contribution: float = Query(500, ge=0, le=10000),
):
    rid = request.state.request_id
    headers = {"x-request-id": rid}
    async with httpx.AsyncClient(timeout=TIMEOUT, headers=headers) as client:
        results = await asyncio.gather(
            client.get(f"{ACCOUNTS_URL}/accounts/{account_id}"),
            client.get(f"{CONTRIBUTIONS_URL}/contributions/summary/{account_id}"),
            client.get(f"{PORTFOLIO_URL}/allocations/{account_id}"),
            return_exceptions=True,  # one failure shouldn't cancel the others
        )
    account_resp, summary_resp, portfolio_resp = results

    # accounts + contributions are required: without them there is no answer.
    for name, resp in (("accounts", account_resp), ("contributions", summary_resp)):
        if isinstance(resp, Exception) or resp.status_code >= 500:
            log.error(f"{name} dependency failed", extra={"request_id": rid})
            raise HTTPException(503, f"{name} service unavailable")
    if account_resp.status_code == 404:
        raise HTTPException(404, "account not found")
    account = account_resp.json()
    balance = float(summary_resp.json()["balance"])

    # portfolio is optional: fall back to a default return and say so.
    degraded = False
    if isinstance(portfolio_resp, Exception) or portfolio_resp.status_code >= 500:
        log.warning("portfolio unavailable, using default return", extra={"request_id": rid})
        annual_return, return_source, degraded = DEFAULT_RETURN, "default (portfolio unavailable)", True
    elif portfolio_resp.status_code == 404:
        annual_return, return_source = DEFAULT_RETURN, "default (no allocation set)"
    else:
        annual_return, return_source = portfolio_resp.json()["net_expected_return"], "portfolio allocation"

    age = date.today().year - account["birth_year"]
    years = retirement_age - age
    if years <= 0:
        raise HTTPException(422, f"already at or past retirement age (current age {age})")

    series = project(balance, monthly_contribution, annual_return, years)
    total_added = monthly_contribution * 12 * years
    final = series[-1]["balance"]
    return {
        "account_id": account_id,
        "current_age": age,
        "retirement_age": retirement_age,
        "current_balance": balance,
        "monthly_contribution": monthly_contribution,
        "annual_return_used": annual_return,
        "return_source": return_source,
        "degraded": degraded,
        "projected_balance": final,
        "total_future_contributions": round(total_added, 2),
        "projected_growth": round(final - balance - total_added, 2),
        "by_year": series,
    }
