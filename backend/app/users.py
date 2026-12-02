import re
import secrets
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.database import get_engine
from app.security import hash_password, require_roles


router = APIRouter(prefix="/api/v1/admin/users", tags=["user administration"])
class CreateUserRequest(BaseModel):
    username: str = Field(min_length=3, max_length=80)
    display_name: str = Field(min_length=1, max_length=160)
    role: Literal["operator", "supervisor", "superadmin"]
    can_export: bool = False

    @field_validator("username")
    @classmethod
    def normalize_username(cls, value: str) -> str:
        normalized = value.strip().lower()
        if not re.fullmatch(r"[a-z0-9._-]{3,80}", normalized):
            raise ValueError(
                "Username may contain lowercase letters, numbers, dots, hyphens, and underscores."
            )
        return normalized

    @field_validator("display_name")
    @classmethod
    def clean_display_name(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("Display name cannot be empty.")
        return normalized


class UserStatusRequest(BaseModel):
    is_active: bool


class UserAccessRequest(BaseModel):
    role: Literal["operator", "supervisor", "superadmin"]
    can_export: bool = False


class UserSummary(BaseModel):
    id: int
    username: str
    display_name: str
    role: str
    can_export: bool
    is_active: bool
    must_change_password: bool


class UserCreatedResponse(UserSummary):
    temporary_password: str


def _temporary_password() -> str:
    return secrets.token_urlsafe(16)


@router.get("", response_model=list[UserSummary])
def list_users(
    _: dict[str, Any] = Depends(require_roles("superadmin")),
) -> list[dict[str, Any]]:
    with get_engine().connect() as connection:
        rows = connection.execute(
            text(
                """
                SELECT u.id, u.username, u.display_name, r.name AS role,
                       u.can_export, u.is_active, u.must_change_password
                FROM app_users AS u
                JOIN roles AS r ON r.id = u.role_id
                ORDER BY u.username
                """
            )
        ).mappings().all()
    return [dict(row) for row in rows]


@router.post("", response_model=UserCreatedResponse, status_code=201)
def create_user(
    payload: CreateUserRequest,
    _: dict[str, Any] = Depends(require_roles("superadmin")),
) -> dict[str, Any]:
    temporary_password = _temporary_password()

    try:
        with get_engine().begin() as connection:
            role = connection.execute(
                text("SELECT id FROM roles WHERE name = :role"),
                {"role": payload.role},
            ).mappings().first()
            if role is None:
                raise HTTPException(status_code=409, detail="User role is not configured.")

            result = connection.execute(
                text(
                    """
                    INSERT INTO app_users (
                        username, display_name, password_hash, role_id,
                        must_change_password, can_export, is_active
                    )
                    VALUES (
                        :username, :display_name, :password_hash, :role_id,
                        TRUE, :can_export, TRUE
                    )
                    """
                ),
                {
                    "username": payload.username,
                    "display_name": payload.display_name,
                    "password_hash": hash_password(temporary_password),
                    "role_id": role["id"],
                    "can_export": payload.can_export,
                },
            )
            user_id = int(result.lastrowid)
    except IntegrityError as exc:
        raise HTTPException(status_code=409, detail="Username is already in use.") from exc

    return {
        "id": user_id,
        "username": payload.username,
        "display_name": payload.display_name,
        "role": payload.role,
        "can_export": payload.can_export,
        "is_active": True,
        "must_change_password": True,
        "temporary_password": temporary_password,
    }


@router.post("/{user_id}/temporary-password")
def reset_temporary_password(
    user_id: int,
    _: dict[str, Any] = Depends(require_roles("superadmin")),
) -> dict[str, str]:
    temporary_password = _temporary_password()
    with get_engine().begin() as connection:
        result = connection.execute(
            text(
                """
                UPDATE app_users
                SET password_hash = :password_hash,
                    must_change_password = TRUE,
                    updated_at = CURRENT_TIMESTAMP(6)
                WHERE id = :user_id
                """
            ),
            {
                "password_hash": hash_password(temporary_password),
                "user_id": user_id,
            },
        )
        if result.rowcount == 0:
            raise HTTPException(status_code=404, detail="User not found.")

    return {
        "temporary_password": temporary_password,
        "message": "Share this temporary password with the user. It is shown only once.",
    }


@router.patch("/{user_id}/access", response_model=UserSummary)
def update_user_access(
    user_id: int,
    payload: UserAccessRequest,
    _: dict[str, Any] = Depends(require_roles("superadmin")),
) -> dict[str, Any]:
    with get_engine().begin() as connection:
        user = connection.execute(
            text(
                """
                SELECT u.id, u.username, u.display_name, u.can_export,
                       u.is_active, u.must_change_password, r.name AS role
                FROM app_users AS u
                JOIN roles AS r ON r.id = u.role_id
                WHERE u.id = :user_id
                FOR UPDATE
                """
            ),
            {"user_id": user_id},
        ).mappings().first()
        if user is None:
            raise HTTPException(status_code=404, detail="User not found.")

        if (
            user["is_active"]
            and user["role"] == "superadmin"
            and payload.role != "superadmin"
        ):
            active_superadmins = connection.execute(
                text(
                    """
                    SELECT COUNT(*) AS total
                    FROM app_users AS u
                    JOIN roles AS r ON r.id = u.role_id
                    WHERE r.name = 'superadmin' AND u.is_active = TRUE
                    """
                )
            ).scalar_one()
            if int(active_superadmins) <= 1:
                raise HTTPException(
                    status_code=409,
                    detail="At least one active superadministrator must remain.",
                )

        target_role = connection.execute(
            text("SELECT id FROM roles WHERE name = :role"),
            {"role": payload.role},
        ).mappings().first()
        if target_role is None:
            raise HTTPException(status_code=409, detail="User role is not configured.")

        connection.execute(
            text(
                """
                UPDATE app_users
                SET role_id = :role_id,
                    can_export = :can_export,
                    updated_at = CURRENT_TIMESTAMP(6)
                WHERE id = :user_id
                """
            ),
            {
                "role_id": target_role["id"],
                "can_export": payload.can_export,
                "user_id": user_id,
            },
        )

    return {
        **dict(user),
        "role": payload.role,
        "can_export": payload.can_export,
    }


@router.patch("/{user_id}/active", response_model=UserSummary)
def set_user_active(
    user_id: int,
    payload: UserStatusRequest,
    actor: dict[str, Any] = Depends(require_roles("superadmin")),
) -> dict[str, Any]:
    if int(actor["id"]) == user_id and not payload.is_active:
        raise HTTPException(status_code=409, detail="You cannot deactivate your own account.")

    with get_engine().begin() as connection:
        user = connection.execute(
            text(
                """
                SELECT u.id, u.username, u.display_name, u.can_export,
                       u.is_active, u.must_change_password, r.name AS role
                FROM app_users AS u
                JOIN roles AS r ON r.id = u.role_id
                WHERE u.id = :user_id
                FOR UPDATE
                """
            ),
            {"user_id": user_id},
        ).mappings().first()
        if user is None:
            raise HTTPException(status_code=404, detail="User not found.")

        if not payload.is_active and user["role"] == "superadmin":
            active_superadmins = connection.execute(
                text(
                    """
                    SELECT COUNT(*) AS total
                    FROM app_users AS u
                    JOIN roles AS r ON r.id = u.role_id
                    WHERE r.name = 'superadmin' AND u.is_active = TRUE
                    """
                )
            ).scalar_one()
            if int(active_superadmins) <= 1:
                raise HTTPException(
                    status_code=409,
                    detail="At least one active superadministrator must remain.",
                )

        connection.execute(
            text(
                """
                UPDATE app_users
                SET is_active = :is_active,
                    updated_at = CURRENT_TIMESTAMP(6)
                WHERE id = :user_id
                """
            ),
            {"is_active": payload.is_active, "user_id": user_id},
        )

    return {
        **dict(user),
        "is_active": payload.is_active,
    }
