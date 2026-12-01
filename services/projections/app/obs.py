"""Observability helpers: JSON logs + request-ID middleware.

Every service carries an identical copy of this file so each one builds on its
own. In a larger company this would be an internal package published to a
private registry (e.g. AWS CodeArtifact).
"""
import json
import logging
import os
import time
import uuid

from fastapi import FastAPI, Request

SERVICE_NAME = os.getenv("SERVICE_NAME", "unknown")
QUIET_PATHS = {"/health", "/ready"}
_EXTRA_KEYS = ("request_id", "method", "path", "status", "duration_ms")


class JsonFormatter(logging.Formatter):
    """One JSON object per line -> easy to search in CloudWatch Logs Insights."""

    def format(self, record: logging.LogRecord) -> str:
        payload = {
            "ts": self.formatTime(record, "%Y-%m-%dT%H:%M:%S%z"),
            "level": record.levelname,
            "service": SERVICE_NAME,
            "msg": record.getMessage(),
        }
        for key in _EXTRA_KEYS:
            if hasattr(record, key):
                payload[key] = getattr(record, key)
        if record.exc_info:
            payload["exc"] = self.formatException(record.exc_info)
        return json.dumps(payload)


def setup_logging() -> logging.Logger:
    handler = logging.StreamHandler()  # stdout -> Docker / awslogs driver
    handler.setFormatter(JsonFormatter())
    root = logging.getLogger()
    root.handlers = [handler]
    root.setLevel(os.getenv("LOG_LEVEL", "INFO"))
    logging.getLogger("uvicorn.access").disabled = True  # we log requests ourselves
    return logging.getLogger(SERVICE_NAME)


def add_request_logging(app: FastAPI, log: logging.Logger) -> None:
    @app.middleware("http")
    async def _log_requests(request: Request, call_next):
        # Reuse the caller's ID so one user click can be traced across services.
        request_id = request.headers.get("x-request-id") or str(uuid.uuid4())
        request.state.request_id = request_id
        start = time.perf_counter()
        response = await call_next(request)
        response.headers["x-request-id"] = request_id
        if request.url.path not in QUIET_PATHS:
            log.info(
                "request",
                extra={
                    "request_id": request_id,
                    "method": request.method,
                    "path": request.url.path,
                    "status": response.status_code,
                    "duration_ms": round((time.perf_counter() - start) * 1000, 1),
                },
            )
        return response
