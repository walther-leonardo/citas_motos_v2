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
    missing = [
        name
        for name, value in (
            ("TIDB_HOST", settings.tidb_host),
            ("TIDB_USER", settings.tidb_user),
            ("TIDB_PASSWORD", settings.tidb_password),
        )
        if not value
    ]
    if missing:
        raise RuntimeError(
            "Missing TiDB configuration: " + ", ".join(missing)
        )

    connect_args: dict[str, object] = {
        "ssl_verify_cert": True,
        "ssl_verify_identity": True,
    }
    if settings.tidb_ca_path:
        connect_args["ssl_ca"] = str(settings.tidb_ca_path)

    database_url = URL.create(
        drivername="mysql+pymysql",
        username=settings.tidb_user,
        password=settings.tidb_password.get_secret_value(),
        host=settings.tidb_host,
        port=settings.tidb_port,
        database=settings.tidb_database,
    )

    return create_engine(
        database_url,
        connect_args=connect_args,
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
