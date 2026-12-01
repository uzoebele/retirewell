"""contributions service: money going in, employer match, annual IRS limits.

Talks to the accounts service over HTTP to validate the account. Note there is
no database foreign key to accounts: each service owns its own data, and the
only way in is the other service's API.
"""
import os
from contextlib import asynccontextmanager
from datetime import date

import httpx
from fastapi import FastAPI, HTTPException, Request
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool
from pydantic import BaseModel, Field

from app.obs import add_request_logging, setup_logging

log = setup_logging()

DATABASE_URL = os.environ["DATABASE_URL"]
ACCOUNTS_URL = os.getenv("ACCOUNTS_URL", "http://accounts:8000")
# Business rules are config, not code: when the IRS changes limits, ops
# changes an env var and redeploys. Defaults are the 2026 employee limits.
EMPLOYER_MATCH_RATE = float(os.getenv("EMPLOYER_MATCH_RATE", "0.5"))
ANNUAL_LIMITS = {
    "401k": float(os.getenv("LIMIT_401K", "24500")),
    "IRA": float(os.getenv("LIMIT_IRA", "7500")),
    "ROTH_IRA": float(os.getenv("LIMIT_IRA", "7500")),
}

SCHEMA = """
CREATE TABLE IF NOT EXISTS contributions (
    id             SERIAL PRIMARY KEY,
    account_id     INT           NOT NULL,
    amount         NUMERIC(12,2) NOT NULL CHECK (amount > 0),
    source         TEXT          NOT NULL CHECK (source IN ('employee', 'employer')),
    contributed_on DATE          NOT NULL DEFAULT CURRENT_DATE
);
CREATE INDEX IF NOT EXISTS idx_contributions_account ON contributions (account_id);
"""

pool = ConnectionPool(DATABASE_URL, min_size=1, max_size=5, open=False,
                      kwargs={"row_factory": dict_row})


@asynccontextmanager
async def lifespan(app: FastAPI):
    pool.open(wait=True, timeout=60)
    with pool.connection() as conn:
        conn.execute(SCHEMA)
    log.info("startup complete")
    yield
    pool.close()


app = FastAPI(title="contributions", lifespan=lifespan)
add_request_logging(app, log)


class ContributionIn(BaseModel):
    account_id: int
    amount: float = Field(gt=0, le=100000)


def fetch_account(account_id: int, request_id: str) -> dict:
    """Call the accounts service. Always set a timeout on network calls."""
    try:
        resp = httpx.get(f"{ACCOUNTS_URL}/accounts/{account_id}",
                         headers={"x-request-id": request_id}, timeout=2.0)
    except httpx.HTTPError:
        log.error("accounts service unreachable", extra={"request_id": request_id})
        raise HTTPException(503, "accounts service unavailable")
    if resp.status_code == 404:
        raise HTTPException(404, "account not found")
    if resp.status_code != 200:
        raise HTTPException(502, "accounts service error")
    return resp.json()


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/ready")
def ready():
    try:
        with pool.connection(timeout=2) as conn:
            conn.execute("SELECT 1")
    except Exception:
        raise HTTPException(503, "database unavailable")
    return {"status": "ready"}


@app.post("/contributions", status_code=201)
def add_contribution(body: ContributionIn, request: Request):
    account = fetch_account(body.account_id, request.state.request_id)
    limit = ANNUAL_LIMITS[account["account_type"]]
    year_start = date(date.today().year, 1, 1)

    with pool.connection() as conn:
        ytd = conn.execute(
            """SELECT COALESCE(SUM(amount), 0) AS total FROM contributions
               WHERE account_id = %s AND source = 'employee' AND contributed_on >= %s""",
            (body.account_id, year_start),
        ).fetchone()["total"]
        if float(ytd) + body.amount > limit:
            raise HTTPException(
                422, f"exceeds {account['account_type']} annual limit of ${limit:,.0f} "
                     f"(already contributed ${float(ytd):,.2f} this year)")

        created = [conn.execute(
            """INSERT INTO contributions (account_id, amount, source)
               VALUES (%s, %s, 'employee') RETURNING *""",
            (body.account_id, body.amount),
        ).fetchone()]
        # Only employer plans (401k) get a match. Employer money doesn't count
        # toward the employee's limit.
        if account["account_type"] == "401k" and EMPLOYER_MATCH_RATE > 0:
            created.append(conn.execute(
                """INSERT INTO contributions (account_id, amount, source)
                   VALUES (%s, %s, 'employer') RETURNING *""",
                (body.account_id, round(body.amount * EMPLOYER_MATCH_RATE, 2)),
            ).fetchone())
    return created


@app.get("/contributions")
def list_contributions(account_id: int):
    with pool.connection() as conn:
        return conn.execute(
            "SELECT * FROM contributions WHERE account_id = %s ORDER BY id", (account_id,)
        ).fetchall()


@app.get("/contributions/summary/{account_id}")
def summary(account_id: int):
    with pool.connection() as conn:
        row = conn.execute(
            """SELECT
                 COALESCE(SUM(amount) FILTER (WHERE source = 'employee'), 0) AS employee_total,
                 COALESCE(SUM(amount) FILTER (WHERE source = 'employer'), 0) AS employer_total,
                 COALESCE(SUM(amount) FILTER (WHERE source = 'employee'
                          AND contributed_on >= date_trunc('year', CURRENT_DATE)), 0) AS ytd_employee
               FROM contributions WHERE account_id = %s""",
            (account_id,),
        ).fetchone()
    row["balance"] = row["employee_total"] + row["employer_total"]
    return {"account_id": account_id, **row}
