from datetime import UTC, datetime, timedelta
import hashlib
from functools import lru_cache
from pathlib import Path
from typing import Any

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from jwt.exceptions import InvalidTokenError
from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict
from pwdlib import PasswordHash
from sqlalchemy import text

from app.database import get_engine


BACKEND_ROOT = Path(__file__).resolve().parents[1]
JWT_ISSUER = "citas-motos-v2"
JWT_ALGORITHM = "HS256"
password_hash = PasswordHash.recommended()
DUMMY_PASSWORD_HASH = password_hash.hash("not-a-real-user-password")
bearer_scheme = HTTPBearer(auto_error=False)


class AuthSettings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=BACKEND_ROOT / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    jwt_secret_key: SecretStr | None = None
    jwt_access_token_minutes: int = 480


@lru_cache
def get_auth_settings() -> AuthSettings:
    return AuthSettings()


def _secret_key() -> str:
    configured = get_auth_settings().jwt_secret_key
    value = configured.get_secret_value() if configured else ""
    if len(value) < 32:
        raise HTTPException(
            status_code=503,
            detail="Authentication is not configured. Set JWT_SECRET_KEY.",
        )
    return value


def token_digest(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def get_authenticated_api_client(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
) -> dict[str, Any]:
    if credentials is None:
        raise _unauthorized()

    token_hash = token_digest(credentials.credentials)
    with get_engine().begin() as connection:
        client = connection.execute(
            text(
                """
                SELECT id, name
                FROM api_clients
                WHERE token_hash = :token_hash AND is_active = TRUE
                """
            ),
            {"token_hash": token_hash},
        ).mappings().first()
        if client is None:
            raise _unauthorized()

        connection.execute(
            text(
                """
                UPDATE api_clients
                SET last_used_at = CURRENT_TIMESTAMP(6)
                WHERE id = :client_id
                """
            ),
            {"client_id": client["id"]},
        )

    return {"id": int(client["id"]), "name": client["name"]}


def hash_password(password: str) -> str:
    return password_hash.hash(password)


def verify_password(password: str, hashed_password: str) -> bool:
    return password_hash.verify(password, hashed_password)


def create_access_token(user: dict[str, Any]) -> tuple[str, int]:
    settings = get_auth_settings()
    expires_in = settings.jwt_access_token_minutes * 60
    now = datetime.now(UTC)
    password_version = (
        user["updated_at"].isoformat() if user.get("updated_at") else ""
    )
    payload = {
        "sub": str(user["id"]),
        "pwdv": password_version,
        "iss": JWT_ISSUER,
        "iat": now,
        "exp": now + timedelta(seconds=expires_in),
    }
    token = jwt.encode(payload, _secret_key(), algorithm=JWT_ALGORITHM)
    return token, expires_in


def _unauthorized() -> HTTPException:
    return HTTPException(
        status_code=401,
        detail="Invalid or expired authentication token.",
        headers={"WWW-Authenticate": "Bearer"},
    )


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
) -> dict[str, Any]:
    if credentials is None:
        raise _unauthorized()

    try:
        payload = jwt.decode(
            credentials.credentials,
            _secret_key(),
            algorithms=[JWT_ALGORITHM],
            issuer=JWT_ISSUER,
        )
        user_id = int(payload["sub"])
        token_password_version = payload.get("pwdv", "")
    except (InvalidTokenError, KeyError, TypeError, ValueError):
        raise _unauthorized()

    with get_engine().connect() as connection:
        user = connection.execute(
            text(
                """
                SELECT u.id, u.username, u.display_name, u.password_hash,
                       u.must_change_password, u.can_export, u.is_active,
                       u.updated_at, r.name AS role
                FROM app_users AS u
                JOIN roles AS r ON r.id = u.role_id
                WHERE u.id = :user_id
                """
            ),
            {"user_id": user_id},
        ).mappings().first()

    if user is None or not user["is_active"]:
        raise _unauthorized()

    database_password_version = (
        user["updated_at"].isoformat() if user["updated_at"] else ""
    )
    if token_password_version != database_password_version:
        raise _unauthorized()

    return dict(user)


def get_authenticated_user(
    user: dict[str, Any] = Depends(get_current_user),
) -> dict[str, Any]:
    if user["must_change_password"]:
        raise HTTPException(
            status_code=403,
            detail="Change your temporary password before using the application.",
        )
    return user


def require_roles(*allowed_roles: str):
    def dependency(
        user: dict[str, Any] = Depends(get_authenticated_user),
    ) -> dict[str, Any]:
        if user["role"] not in allowed_roles:
            raise HTTPException(status_code=403, detail="Insufficient permissions.")
        return user

    return dependency
