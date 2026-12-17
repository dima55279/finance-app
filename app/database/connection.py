from collections.abc import AsyncIterator

from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from app.settings import get_settings

settings = get_settings()
engine = create_async_engine(
    settings.database_url, pool_pre_ping=True, pool_size=settings.pool_size,
    max_overflow=settings.max_overflow, pool_timeout=2, hide_parameters=True,
    connect_args={"timeout": 3},
)
session_maker = async_sessionmaker(engine, expire_on_commit=False)


async def get_session() -> AsyncIterator[AsyncSession]:
    async with session_maker() as session:
        yield session
