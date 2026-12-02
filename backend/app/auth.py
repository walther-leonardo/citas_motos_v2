from typing import Any

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import text

from app.database import get_engine
from app.security import (
    create_access_token,
    get_current_user,
    hash_password,
    verify_password,
)


router = APIRouter(prefix="/api/v1/auth", tags=["authentication"])


class LoginRequest(BaseModel):
    username: str = Field(min_length=1, max_length=80)
    password: str = Field(min_length=1, max_length=1024)


class PasswordChangeRequest(BaseModel):
    current_password: str = Field(min_length=1, max_length=1024)
    new_password: str = Field(min_length=12, max_length=128)


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int
    must_change_password: bool


class CurrentUserResponse(BaseModel):
    id: int
    username: str
    display_name: str
    role: str
    must_change_password: bool
    can_export: bool


def _public_user(user: dict[str, Any]) -> CurrentUserResponse:
    return CurrentUserResponse(
        id=int(user["id"]),
        username=user["username"],
        display_name=user["display_name"],
        role=user["role"],
        must_change_password=bool(user["must_change_password"]),
        can_export=bool(user["can_export"]),
    )


@router.post("/token", response_model=TokenResponse)
def login(payload: LoginRequest) -> TokenResponse:
    username = payload.username.strip().lower()

    with get_engine().connect() as connection:
        user = connection.execute(
            text(
                """
                SELECT u.id, u.username, u.display_name, u.password_hash,
                       u.must_change_password, u.can_export, u.is_active,
                       u.updated_at, r.name AS role
                FROM app_users AS u
                JOIN roles AS r ON r.id = u.role_id
                WHERE u.username = :username
                """
            ),
            {"username": username},
        ).mappings().first()

    if user is None:
        verify_password(payload.password, _dummy_hash())
        raise HTTPException(status_code=401, detail="Invalid username or password.")

    if not verify_password(payload.password, user["password_hash"]) or not user["is_active"]:
        raise HTTPException(status_code=401, detail="Invalid username or password.")

    token, expires_in = create_access_token(dict(user))
    return TokenResponse(
        access_token=token,
        expires_in=expires_in,
        must_change_password=bool(user["must_change_password"]),
    )


def _dummy_hash() -> str:
    from app.security import DUMMY_PASSWORD_HASH

    return DUMMY_PASSWORD_HASH


@router.get("/me", response_model=CurrentUserResponse)
def read_current_user(
    user: dict[str, Any] = Depends(get_current_user),
) -> CurrentUserResponse:
    return _public_user(user)


@router.post("/change-password", response_model=TokenResponse)
def change_password(
    payload: PasswordChangeRequest,
    user: dict[str, Any] = Depends(get_current_user),
) -> TokenResponse:
    if not verify_password(payload.current_password, user["password_hash"]):
        raise HTTPException(status_code=400, detail="Current password is incorrect.")

    if verify_password(payload.new_password, user["password_hash"]):
        raise HTTPException(
            status_code=400,
            detail="Choose a password different from the current one.",
        )

    with get_engine().begin() as connection:
        connection.execute(
            text(
                """
                UPDATE app_users
                SET password_hash = :password_hash,
                    must_change_password = FALSE,
                    updated_at = CURRENT_TIMESTAMP(6)
                WHERE id = :user_id
                """
            ),
            {
                "password_hash": hash_password(payload.new_password),
                "user_id": user["id"],
            },
        )
        updated_user = connection.execute(
            text(
                """
                SELECT u.id, u.updated_at
                FROM app_users AS u
                WHERE u.id = :user_id
                """
            ),
            {"user_id": user["id"]},
        ).mappings().one()

    token, expires_in = create_access_token(dict(updated_user))
    return TokenResponse(
        access_token=token,
        expires_in=expires_in,
        must_change_password=False,
    )
