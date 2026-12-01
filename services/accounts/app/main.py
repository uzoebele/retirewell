"""accounts service: owns retirement accounts (who, what type, salary)."""
import os
from contextlib import asynccontextmanager
from typing import Literal

import psycopg
from fastapi import FastAPI, HTTPException
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool
from pydantic import BaseModel, Field

from app.obs import add_request_logging, setup_logging

log = setup_logging()

# Config comes from environment variables (12-factor). On ECS these are set in
# the task definition; secrets come from Secrets Manager, never the image.
DATABASE_URL = os.environ["DATABASE_URL"]

SCHEMA = """
CREATE TABLE IF NOT EXISTS accounts (
    id            SERIAL PRIMARY KEY,
    owner_name    TEXT          NOT NULL,
    email         TEXT          NOT NULL UNIQUE,
    account_type  TEXT          NOT NULL,
    birth_year    INT           NOT NULL,
    annual_salary NUMERIC(12,2) NOT NULL,
    created_at    TIMESTAMPTZ   NOT NULL DEFAULT now()
);
"""

pool = ConnectionPool(DATABASE_URL, min_size=1, max_size=5, open=False,
                      kwargs={"row_factory": dict_row})


@asynccontextmanager
async def lifespan(app: FastAPI):
    # wait=True retries until the DB accepts connections (or 60s passes), so
    # the container survives starting before Postgres is ready.
    pool.open(wait=True, timeout=60)
    with pool.connection() as conn:
        conn.execute(SCHEMA)
    log.info("startup complete")
    yield
    pool.close()  # runs on SIGTERM -> clean shutdown when ECS stops the task


app = FastAPI(title="accounts", lifespan=lifespan)
add_request_logging(app, log)


class AccountIn(BaseModel):
    owner_name: str = Field(min_length=1, max_length=100)
    email: str = Field(pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
    account_type: Literal["401k", "IRA", "ROTH_IRA"]
    birth_year: int = Field(ge=1940, le=2010)
    annual_salary: float = Field(ge=0)


@app.get("/health")
def health():
    """Liveness: is the process up? Deliberately does NOT touch the DB."""
    return {"status": "ok"}


@app.get("/ready")
def ready():
    """Readiness: can we actually serve traffic (DB reachable)?"""
    try:
        with pool.connection(timeout=2) as conn:
            conn.execute("SELECT 1")
    except Exception:
        raise HTTPException(503, "database unavailable")
    return {"status": "ready"}


@app.post("/accounts", status_code=201)
def create_account(body: AccountIn):
    try:
        with pool.connection() as conn:
            row = conn.execute(
                """INSERT INTO accounts (owner_name, email, account_type, birth_year, annual_salary)
                   VALUES (%s, %s, %s, %s, %s) RETURNING *""",
                (body.owner_name, body.email, body.account_type, body.birth_year, body.annual_salary),
            ).fetchone()
    except psycopg.errors.UniqueViolation:
        raise HTTPException(409, "an account with that email already exists")
    log.info("account created", extra={"path": f"/accounts/{row['id']}"})
    return row


@app.get("/accounts")
def list_accounts():
    with pool.connection() as conn:
        return conn.execute("SELECT * FROM accounts ORDER BY id").fetchall()


@app.get("/accounts/{account_id}")
def get_account(account_id: int):
    with pool.connection() as conn:
        row = conn.execute("SELECT * FROM accounts WHERE id = %s", (account_id,)).fetchone()
    if row is None:
        raise HTTPException(404, "account not found")
    return row
