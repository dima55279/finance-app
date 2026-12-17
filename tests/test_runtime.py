import os
import secrets
import subprocess
import sys

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import URL
from sqlalchemy.ext.asyncio import create_async_engine


@pytest.fixture
def settings_env(monkeypatch):
    monkeypatch.setenv("POSTGRES_PASSWORD", secrets.token_hex(16))
    monkeypatch.setenv("JWT_SECRET", secrets.token_hex(32))


@pytest.mark.asyncio
async def test_health_and_http_metrics_when_database_is_unreachable(settings_env, monkeypatch):
    from app import main

    # Exercise a real failed PostgreSQL connection even if the integration
    # suite has already imported the application with a reachable database.
    unreachable_socket_dir = "/nonexistent-finance-postgres-socket"
    unreachable = create_async_engine(URL.create("postgresql+asyncpg", host=unreachable_socket_dir))
    monkeypatch.setattr(main, "engine", unreachable)

    def sample(body, series):
        for line in body.splitlines():
            if line.startswith(series + " "):
                return int(line.split()[-1])
        return 0

    async with main.app.router.lifespan_context(main.app):
        async with AsyncClient(transport=ASGITransport(app=main.app), base_url="http://localhost") as client:
            before = (await client.get("/metrics")).text
            assert (await client.get("/health/live")).status_code == 200
            assert (await client.get("/health/ready")).status_code == 503
            assert (await client.get("/user/me")).status_code == 401
            after = (await client.get("/metrics")).text

    for series in (
        'finance_http_requests_total{status="401"}',
        'finance_http_request_duration_seconds_bucket{le="+Inf"}',
    ):
        assert sample(after, series) == sample(before, series) + 1
    errors = 'finance_http_requests_total{status="503"}'
    assert sample(after, errors) == sample(before, errors)


def test_two_processes_verify_the_same_jwt(settings_env):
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
