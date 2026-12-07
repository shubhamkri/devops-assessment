"""Sample API used to demonstrate the DevOps platform.

Endpoints
---------
GET /                 -> service banner
GET /healthz          -> liveness probe (process is up)
GET /readyz           -> readiness probe (dependencies reachable)
GET /api/v1/info      -> build / runtime information
GET /metrics          -> Prometheus metrics
"""

from __future__ import annotations

import logging
import os
import socket
import time
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, Response
from fastapi.responses import JSONResponse
from prometheus_client import (
    CONTENT_TYPE_LATEST,
    Counter,
    Gauge,
    Histogram,
    generate_latest,
)

from app.config import settings
from app.logging_config import configure_logging

configure_logging(settings.log_level)
logger = logging.getLogger("sample-app")

# ---------------------------------------------------------------------------
# Prometheus metrics (RED method: Rate, Errors, Duration)
# ---------------------------------------------------------------------------
REQUESTS = Counter(
    "http_requests_total",
    "Total HTTP requests",
    ["method", "path", "status"],
)
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["method", "path"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5),
)
IN_PROGRESS = Gauge("http_requests_in_progress", "In-flight HTTP requests")
APP_INFO = Gauge("app_info", "Static build information", ["version", "environment"])


@asynccontextmanager
async def lifespan(_: FastAPI):
    APP_INFO.labels(settings.app_version, settings.environment).set(1)
    logger.info(
        "application started",
        extra={"version": settings.app_version, "environment": settings.environment},
    )
    yield
    logger.info("application shutting down")


app = FastAPI(title="sample-app", version=settings.app_version, lifespan=lifespan)


def _route_template(request: Request) -> str:
    """Use the route template (e.g. /items/{id}) to keep metric cardinality low."""
    route = request.scope.get("route")
    return getattr(route, "path", "unmatched")


@app.middleware("http")
async def observe_requests(request: Request, call_next):
    start = time.perf_counter()
    IN_PROGRESS.inc()
    status = 500
    try:
        response: Response = await call_next(request)
        status = response.status_code
        return response
    finally:
        IN_PROGRESS.dec()
        path = _route_template(request)
        elapsed = time.perf_counter() - start
        if path not in ("/metrics", "/healthz", "/readyz"):
            REQUESTS.labels(request.method, path, str(status)).inc()
            LATENCY.labels(request.method, path).observe(elapsed)
            logger.info(
                "request completed",
                extra={
                    "method": request.method,
                    "path": request.url.path,
                    "status": status,
                    "duration_ms": round(elapsed * 1000, 2),
                    "client_ip": request.client.host if request.client else None,
                },
            )


@app.get("/")
def root() -> dict:
    return {"service": "sample-app", "status": "ok"}


@app.get("/healthz")
def healthz() -> dict:
    return {"status": "alive"}


def _database_reachable() -> bool:
    """TCP check against the database, only when one is configured."""
    if not settings.db_host:
        return True
    try:
        with socket.create_connection((settings.db_host, settings.db_port), timeout=2):
            return True
    except OSError:
        logger.warning("database not reachable", extra={"db_host": settings.db_host})
        return False


@app.get("/readyz")
def readyz():
    checks = {"database": _database_reachable()}
    ready = all(checks.values())
    return JSONResponse(
        status_code=200 if ready else 503,
        content={"status": "ready" if ready else "not_ready", "checks": checks},
    )


@app.get("/api/v1/info")
def info() -> dict:
    return {
        "version": settings.app_version,
        "environment": settings.environment,
        "hostname": socket.gethostname(),
        "pid": os.getpid(),
    }


@app.get("/metrics")
def metrics() -> Response:
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)
