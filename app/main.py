import asyncio
import os
import socket
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, PlainTextResponse
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from .database.connection import engine
from .metrics import HttpMetrics
from .routes.categories import category_router
from .routes.operations import operation_router
from .routes.users import user_router
from .settings import get_settings


@asynccontextmanager
async def lifespan(_: FastAPI):
    try:
        yield
    finally:
        await engine.dispose()


app = FastAPI(lifespan=lifespan)
origins = [origin.strip() for origin in get_settings().cors_origins.split(",") if origin.strip()]
if origins:
    app.add_middleware(CORSMiddleware, allow_origins=origins, allow_methods=["*"], allow_headers=["*"])

metrics = HttpMetrics()
app.add_middleware(HttpMetrics.Middleware, metrics=metrics)

app.include_router(user_router)
app.include_router(category_router)
app.include_router(operation_router)


@app.get("/health/live", include_in_schema=False)
async def live():
    return {"status": "ok"}


@app.get("/health/ready", include_in_schema=False)
async def ready():
    try:
        async def ping():
            async with engine.connect() as conn:
                await conn.execute(text("SELECT 1"))

        await asyncio.wait_for(ping(), timeout=2)
    except (SQLAlchemyError, OSError, TimeoutError):
        return JSONResponse({"status": "database unavailable"}, status_code=503)
    return JSONResponse(
        {"status": "ok"},
        headers={
            "X-Finance-Backend": socket.gethostname(),
            "X-Finance-Version": os.getenv("FINANCE_BUILD_VERSION", "local"),
        },
    )


@app.get("/metrics", include_in_schema=False)
async def scrape():
    return PlainTextResponse(metrics.render(), media_type="text/plain; version=0.0.4")
