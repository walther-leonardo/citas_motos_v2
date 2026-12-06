import os

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app.auth import router as auth_router
from app.booking_options import options_router, admin_router as booking_admin_router
from app.api_clients import router as api_clients_router
from app.appointments import router as appointments_router
from app.call_center import router as call_center_router
from app.availability import router as availability_router
from app.catalog import admin_router as catalog_admin_router
from app.catalog import router as catalog_router
from app.planner import router as planner_router
from app.schedules import router as schedules_router
from app.exports import router as exports_router
from app.database import get_engine
from app.users import router as users_router


app = FastAPI(
    title="Citas Motos API",
    version="2.0.0",
    description="API interna para la gestión de citas de motos.",
)

frontend_origins = [
    origin.strip()
    for origin in os.getenv("FRONTEND_ORIGINS", "").split(",")
    if origin.strip()
]
app.add_middleware(
    CORSMiddleware,
    allow_origins=frontend_origins,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Accept", "Authorization", "Content-Type"],
)

app.include_router(auth_router)
app.include_router(options_router)
app.include_router(booking_admin_router)
app.include_router(api_clients_router)
app.include_router(appointments_router)
app.include_router(call_center_router)
app.include_router(users_router)
app.include_router(exports_router)
app.include_router(schedules_router)
app.include_router(catalog_router)
app.include_router(catalog_admin_router)
app.include_router(planner_router)
app.include_router(availability_router)


@app.get("/health", tags=["health"])
def health_check() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/health/database", tags=["health"])
def database_health_check() -> dict[str, str]:
    try:
        with get_engine().connect() as connection:
            connection.execute(text("SELECT 1"))
    except (RuntimeError, SQLAlchemyError) as exc:
        raise HTTPException(
            status_code=503,
            detail="Database connection unavailable.",
        ) from exc

    return {"status": "ok", "database": "connected"}

