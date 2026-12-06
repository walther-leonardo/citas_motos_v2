import secrets
from datetime import datetime
from typing import Any

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import text

from app.database import get_engine
from app.security import require_roles, token_digest


router = APIRouter(
    prefix="/api/v1/admin/api-clients",
    tags=["API client administration"],
    dependencies=[Depends(require_roles("superadmin"))],
)


class ApiClientCreateRequest(BaseModel):
    name: str = Field(min_length=2, max_length=120)

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("API client name cannot be empty.")
        return cleaned


class ApiClientActiveRequest(BaseModel):
    is_active: bool


class ApiClientSummary(BaseModel):
    id: int
    name: str
    is_active: bool
    created_at: datetime
    last_used_at: datetime | None


@router.get("", response_model=list[ApiClientSummary])
def list_api_clients() -> list[dict[str, Any]]:
    with get_engine().connect() as connection:
        rows = connection.execute(
            text(
                """
                SELECT id, name, is_active, created_at, last_used_at
                FROM api_clients
                ORDER BY id
                """
            )
        ).mappings().all()
    return [dict(row) for row in rows]


@router.post("", status_code=201)
def create_api_client(
    payload: ApiClientCreateRequest,
    actor: dict[str, Any] = Depends(require_roles("superadmin")),
) -> dict[str, Any]:
    token = secrets.token_urlsafe(32)
    token_hash = token_digest(token)

    with get_engine().begin() as connection:
        result = connection.execute(
            text(
                """
                INSERT INTO api_clients (
                    name, token_hash, is_active, created_by_user_id
                )
                VALUES (:name, :token_hash, TRUE, :created_by_user_id)
                """
            ),
            {
                "name": payload.name,
                "token_hash": token_hash,
                "created_by_user_id": actor["id"],
            },
        )
        client_id = int(result.lastrowid)
        client = connection.execute(
            text(
                """
                SELECT id, name, is_active, created_at, last_used_at
                FROM api_clients
                WHERE id = :client_id
                """
            ),
            {"client_id": client_id},
        ).mappings().one()

    return {
        **dict(client),
        "id": int(client["id"]),
        "access_token": token,
        "message": "Copy this token now. It will not be shown again.",
    }


@router.patch("/{client_id}/active", response_model=ApiClientSummary)
def set_api_client_active(
    client_id: int,
    payload: ApiClientActiveRequest,
) -> dict[str, Any]:
    with get_engine().begin() as connection:
        result = connection.execute(
            text(
                """
                UPDATE api_clients
                SET is_active = :is_active
                WHERE id = :client_id
                """
            ),
            {"is_active": payload.is_active, "client_id": client_id},
        )
        if result.rowcount == 0:
            raise HTTPException(status_code=404, detail="API client not found.")

        client = connection.execute(
            text(
                """
                SELECT id, name, is_active, created_at, last_used_at
                FROM api_clients
                WHERE id = :client_id
                """
            ),
            {"client_id": client_id},
        ).mappings().one()

    return {**dict(client), "id": int(client["id"])}
