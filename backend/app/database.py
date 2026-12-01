from functools import lru_cache
from pathlib import Path

from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy import URL, create_engine
from sqlalchemy.engine import Engine
from sqlalchemy.orm import sessionmaker


BACKEND_ROOT = Path(__file__).resolve().parents[1]


class DatabaseSettings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=BACKEND_ROOT / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    tidb_host: str = ""
    tidb_port: int = 4000
    tidb_user: str = ""
    tidb_password: SecretStr | None = None
    tidb_database: str = "citas_motos_v2"
    tidb_ca_path: Path | None = None


@lru_cache
def get_database_settings() -> DatabaseSettings:
    return DatabaseSettings()


@lru_cache
def get_engine() -> Engine:
    settings = get_database_settings()
    password = settings.tidb_password
    ca_path = settings.tidb_ca_path

    if (
        not settings.tidb_host
        or not settings.tidb_user
        or password is None
        or not password.get_secret_value()
        or ca_path is None
        or not ca_path.is_file()
    ):
        raise RuntimeError(
            "Set TIDB_HOST, TIDB_USER, TIDB_PASSWORD, and a valid "
            "TIDB_CA_PATH in backend/.env."
        )

    database_url = URL.create(
        drivername="mysql+pymysql",
        username=settings.tidb_user,
        password=password.get_secret_value(),
        host=settings.tidb_host,
        port=settings.tidb_port,
        database=settings.tidb_database,
    )

    return create_engine(
        database_url,
        connect_args={
            "ssl_verify_cert": True,
            "ssl_verify_identity": True,
            "ssl_ca": str(ca_path),
        },
        pool_pre_ping=True,
        pool_recycle=300,
    )


@lru_cache
def get_session_factory() -> sessionmaker:
    return sessionmaker(
        bind=get_engine(),
        autoflush=False,
        expire_on_commit=False,
    )
