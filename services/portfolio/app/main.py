"""portfolio service: fund catalog + how each account splits its money.

Fund returns and fees below are made-up illustrative numbers for the demo.
"""
import os
from contextlib import asynccontextmanager

import psycopg
from fastapi import FastAPI, HTTPException
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool
from pydantic import BaseModel, Field

from app.obs import add_request_logging, setup_logging

log = setup_logging()

DATABASE_URL = os.environ["DATABASE_URL"]

SCHEMA = """
CREATE TABLE IF NOT EXISTS funds (
    id              TEXT PRIMARY KEY,
    name            TEXT         NOT NULL,
    asset_class     TEXT         NOT NULL,
    expected_return NUMERIC(5,4) NOT NULL,
    expense_ratio   NUMERIC(5,4) NOT NULL
);
CREATE TABLE IF NOT EXISTS allocations (
    account_id INT          NOT NULL,
    fund_id    TEXT         NOT NULL REFERENCES funds (id),
    percent    NUMERIC(5,2) NOT NULL CHECK (percent > 0 AND percent <= 100),
    PRIMARY KEY (account_id, fund_id)
);
INSERT INTO funds (id, name, asset_class, expected_return, expense_ratio) VALUES
    ('TD2055', 'Target Date 2055 Fund',           'target-date',  0.0680, 0.0035),
    ('USLC',   'US Large-Cap Index Fund',         'us-equity',    0.0750, 0.0005),
    ('INTL',   'International Equity Index Fund', 'intl-equity',  0.0650, 0.0010),
    ('BOND',   'US Aggregate Bond Index Fund',    'fixed-income', 0.0400, 0.0005),
    ('STBL',   'Stable Value Fund',               'stable-value', 0.0250, 0.0030)
ON CONFLICT (id) DO NOTHING;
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


app = FastAPI(title="portfolio", lifespan=lifespan)
add_request_logging(app, log)


class Slice(BaseModel):
    fund_id: str
    percent: float = Field(gt=0, le=100)


class AllocationIn(BaseModel):
    allocations: list[Slice] = Field(min_length=1)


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


@app.get("/funds")
def list_funds():
    with pool.connection() as conn:
        return conn.execute("SELECT * FROM funds ORDER BY id").fetchall()


@app.put("/allocations/{account_id}")
def set_allocation(account_id: int, body: AllocationIn):
    fund_ids = [s.fund_id for s in body.allocations]
    if len(set(fund_ids)) != len(fund_ids):
        raise HTTPException(422, "each fund may appear only once")
    if round(sum(s.percent for s in body.allocations), 2) != 100:
        raise HTTPException(422, "allocation percentages must add up to 100")
    try:
        # One transaction: delete old + insert new. Either all of it happens or none.
        with pool.connection() as conn:
            conn.execute("DELETE FROM allocations WHERE account_id = %s", (account_id,))
            for s in body.allocations:
                conn.execute(
                    "INSERT INTO allocations (account_id, fund_id, percent) VALUES (%s, %s, %s)",
                    (account_id, s.fund_id, s.percent),
                )
    except psycopg.errors.ForeignKeyViolation:
        raise HTTPException(422, "unknown fund id")
    return get_allocation(account_id)


@app.get("/allocations/{account_id}")
def get_allocation(account_id: int):
    with pool.connection() as conn:
        rows = conn.execute(
            """SELECT a.fund_id, f.name, a.percent, f.expected_return, f.expense_ratio
               FROM allocations a JOIN funds f ON f.id = a.fund_id
               WHERE a.account_id = %s ORDER BY a.percent DESC""",
            (account_id,),
        ).fetchall()
    if not rows:
        raise HTTPException(404, "no allocation set for this account")
    # Blended return after fees, weighted by how much money is in each fund.
    net = sum(float(r["percent"]) / 100 * float(r["expected_return"] - r["expense_ratio"])
              for r in rows)
    return {"account_id": account_id, "funds": rows, "net_expected_return": round(net, 4)}
