import os
import secrets

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy import URL, text
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

# Application settings are required at import. Tests override the database
# dependency and use a dedicated database configured separately below.
os.environ["POSTGRES_DB"] = "finance_app_test_db"
os.environ.setdefault("POSTGRES_PASSWORD", secrets.token_hex(16))
os.environ.setdefault("JWT_SECRET", secrets.token_hex(32))

from app.database.base import Base
from app.database.connection import get_session
from app.main import app


@pytest_asyncio.fixture(scope="session")
async def database():
    password = os.environ.get("TEST_POSTGRES_PASSWORD")
    if not password:
        pytest.fail("Set TEST_POSTGRES_PASSWORD for the disposable finance_app_test_db database")
    engine = create_async_engine(
        URL.create(
            "postgresql+asyncpg",
            username=os.environ.get("TEST_POSTGRES_USER", "finance"),
            password=password,
            host=os.environ.get("TEST_POSTGRES_HOST", "127.0.0.1"),
            port=int(os.environ.get("TEST_POSTGRES_PORT", "5432")),
            database="finance_app_test_db",
        ),
        poolclass=NullPool,
    )
    try:
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        yield engine
    finally:
        await engine.dispose()


@pytest_asyncio.fixture(autouse=True)
async def clean_tables(database):
    async with database.begin() as conn:
        for table in ("operations", "categories", "users"):
            await conn.execute(text(f"DELETE FROM {table}"))


@pytest_asyncio.fixture
async def client(database):
    sessions = async_sessionmaker(database, expire_on_commit=False)

    async def override_session():
        async with sessions() as session:
            yield session

    app.dependency_overrides[get_session] = override_session
    try:
        async with AsyncClient(
            transport=ASGITransport(app=app), base_url="http://localhost",
        ) as client:
            yield client
    finally:
        app.dependency_overrides.clear()
