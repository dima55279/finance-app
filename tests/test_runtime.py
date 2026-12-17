import os
import secrets
import subprocess
import sys

import pytest
from httpx import ASGITransport, AsyncClient


@pytest.fixture
def configured_app(monkeypatch):
    monkeypatch.setenv("POSTGRES_PASSWORD", secrets.token_hex(16))
    monkeypatch.setenv("JWT_SECRET", secrets.token_hex(32))
    monkeypatch.setenv("POSTGRES_HOST", "/nonexistent-finance-postgres-socket")
    from app.settings import get_settings

    get_settings.cache_clear()
    from app.main import app

    try:
        yield app
    finally:
        get_settings.cache_clear()


@pytest.mark.asyncio
async def test_health_and_http_metrics_when_database_is_unreachable(configured_app):
    async with AsyncClient(transport=ASGITransport(app=configured_app), base_url="http://localhost") as client:
        assert (await client.get("/health/live")).status_code == 200
        assert (await client.get("/health/ready")).status_code == 503
        assert (await client.get("/user/me")).status_code == 401
        metrics = (await client.get("/metrics")).text
        assert 'finance_http_requests_total{status="401"} 1' in metrics
        assert 'finance_http_request_duration_seconds_bucket{le="+Inf"} 1' in metrics
        assert 'status="503"' not in metrics


def test_two_processes_verify_the_same_jwt(configured_app):
    env = os.environ.copy()
    token = subprocess.check_output(
        [sys.executable, "-c", "from app.auth.jwt_handler import create_access_token;"
         "print(create_access_token('course@example.com'))"], env=env, text=True,
    ).strip()
    verify = (
        "import os; from app.auth.jwt_handler import verify_access_token; "
        "assert verify_access_token(os.environ['COURSE_TEST_TOKEN'])['user'] == 'course@example.com'"
    )
    env["COURSE_TEST_TOKEN"] = token
    subprocess.run([sys.executable, "-c", verify], env=env, check=True)
    env["JWT_SECRET"] = secrets.token_hex(32)
    assert subprocess.run(
        [sys.executable, "-c", verify], env=env, capture_output=True,
    ).returncode != 0
