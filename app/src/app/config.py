"""Runtime configuration, read from environment variables (12-factor)."""

from __future__ import annotations

import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    app_version: str = os.getenv("APP_VERSION", "dev")
    environment: str = os.getenv("ENVIRONMENT", "local")
    log_level: str = os.getenv("LOG_LEVEL", "INFO")
    # Database connection details are injected from AWS Secrets Manager
    # via External Secrets Operator; never baked into the image.
    db_host: str | None = os.getenv("DB_HOST") or None
    db_port: int = int(os.getenv("DB_PORT", "5432"))


settings = Settings()
