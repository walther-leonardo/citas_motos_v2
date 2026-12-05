from typing import Any

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel
from sqlalchemy import text

from app.database import get_engine
from app.security import get_authenticated_user


router = APIRouter(
    prefix="/api/v1",
    tags=["catalog"],
    dependencies=[Depends(get_authenticated_user)],
)


class BranchOption(BaseModel):
    id: int
    code: str
    name: str


class ServiceOption(BaseModel):
    id: int
    name: str
    sort_order: int


def _fetch_all(
    statement: str,
    parameters: dict[str, Any] | None = None,
) -> list[dict[str, Any]]:
    with get_engine().connect() as connection:
        result = connection.execute(text(statement), parameters or {})
        return [dict(row) for row in result.mappings().all()]


@router.get("/branches", response_model=list[BranchOption])
def list_branches() -> list[dict[str, Any]]:
    return _fetch_all(
        """
        SELECT id, code, name
        FROM branches
        WHERE is_active = TRUE
        ORDER BY id
        """
    )


@router.get("/catalog/levels/1", response_model=list[ServiceOption])
def list_service_level_1() -> list[dict[str, Any]]:
    return _fetch_all(
        """
        SELECT id, name, sort_order
        FROM service_level_1
        WHERE is_active = TRUE
        ORDER BY sort_order, id
        """
    )


@router.get("/catalog/levels/2", response_model=list[ServiceOption])
def list_service_level_2(
    level_1_id: int = Query(gt=0),
) -> list[dict[str, Any]]:
    return _fetch_all(
        """
        SELECT id, name, sort_order
        FROM service_level_2
        WHERE service_level_1_id = :level_1_id
          AND is_active = TRUE
        ORDER BY sort_order, id
        """,
        {"level_1_id": level_1_id},
    )


@router.get("/catalog/levels/3", response_model=list[ServiceOption])
def list_service_level_3(
    level_2_id: int = Query(gt=0),
) -> list[dict[str, Any]]:
    return _fetch_all(
        """
        SELECT id, name, sort_order
        FROM service_level_3
        WHERE service_level_2_id = :level_2_id
          AND is_active = TRUE
        ORDER BY sort_order, id
        """,
        {"level_2_id": level_2_id},
    )
