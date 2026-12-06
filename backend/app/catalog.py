from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Path, Query
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.database import get_engine
from app.security import get_authenticated_user, require_roles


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


admin_router = APIRouter(
    prefix="/api/v1/admin/catalog",
    tags=["catalog administration"],
    dependencies=[Depends(require_roles("supervisor", "superadmin"))],
)

_TABLES = {1: "service_level_1", 2: "service_level_2", 3: "service_level_3"}
_MAX_NAME = {1: 120, 2: 160, 3: 180}


class CatalogEntry(BaseModel):
    id: int
    parent_id: int | None
    name: str
    sort_order: int
    is_active: bool


class CatalogCreate(BaseModel):
    name: str = Field(min_length=1, max_length=180)
    sort_order: int = Field(default=0, ge=0, le=65535)
    parent_id: int | None = Field(default=None, gt=0)

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        name = value.strip()
        if not name:
            raise ValueError("Service name cannot be blank.")
        return name


class CatalogEdit(BaseModel):
    name: str = Field(min_length=1, max_length=180)
    sort_order: int = Field(ge=0, le=65535)
    is_active: bool

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        name = value.strip()
        if not name:
            raise ValueError("Service name cannot be blank.")
        return name


def _table(level: int) -> tuple[str, str | None]:
    table = _TABLES[level]
    parent_column = None if level == 1 else f"service_level_{level - 1}_id"
    return table, parent_column


def _entry(row: Any, parent_column: str | None) -> dict[str, Any]:
    entry = dict(row)
    entry["parent_id"] = entry.pop(parent_column) if parent_column else None
    return entry


@admin_router.get("/levels/{level}", response_model=list[CatalogEntry])
def list_catalog_entries(level: int = Path(ge=1, le=3)) -> list[dict[str, Any]]:
    table, parent_column = _table(level)
    rows = _fetch_all(f"""
        SELECT id, {parent_column + ',' if parent_column else ''} name, sort_order, is_active
        FROM {table}
        ORDER BY {parent_column + ',' if parent_column else ''} sort_order, id
    """)
    return [_entry(row, parent_column) for row in rows]


@admin_router.post("/levels/{level}", response_model=CatalogEntry, status_code=201)
def create_catalog_entry(
    payload: CatalogCreate,
    level: int = Path(ge=1, le=3),
) -> dict[str, Any]:
    table, parent_column = _table(level)
    if len(payload.name) > _MAX_NAME[level]:
        raise HTTPException(status_code=422, detail="Service name is too long for this level.")
    if (parent_column is None) != (payload.parent_id is None):
        raise HTTPException(status_code=422, detail="A parent is required only for levels 2 and 3.")
    try:
        with get_engine().begin() as connection:
            if parent_column:
                parent = connection.execute(
                    text(
                        "SELECT l2.id FROM service_level_2 AS l2 "
                        "JOIN service_level_1 AS l1 ON l1.id = l2.service_level_1_id "
                        "WHERE l2.id = :id AND l2.is_active = TRUE AND l1.is_active = TRUE"
                        if level == 3 else
                        "SELECT id FROM service_level_1 WHERE id = :id AND is_active = TRUE"
                    ),
                    {"id": payload.parent_id},
                ).first()
                if parent is None:
                    raise HTTPException(status_code=409, detail="The parent service is inactive or missing.")
            columns = "name, sort_order, is_active" + (f", {parent_column}" if parent_column else "")
            values = ":name, :sort_order, TRUE" + (", :parent_id" if parent_column else "")
            result = connection.execute(
                text(f"INSERT INTO {table} ({columns}) VALUES ({values})"),
                {"name": payload.name, "sort_order": payload.sort_order, "parent_id": payload.parent_id},
            )
            entry_id = int(result.lastrowid)
    except IntegrityError as exc:
        raise HTTPException(status_code=409, detail="This service already exists in its parent.") from exc
    return {"id": entry_id, "parent_id": payload.parent_id,
            "name": payload.name, "sort_order": payload.sort_order, "is_active": True}


@admin_router.patch("/levels/{level}/{entry_id}", response_model=CatalogEntry)
def update_catalog_entry(
    payload: CatalogEdit,
    level: int = Path(ge=1, le=3),
    entry_id: int = Path(gt=0),
) -> dict[str, Any]:
    table, parent_column = _table(level)
    if len(payload.name) > _MAX_NAME[level]:
        raise HTTPException(status_code=422, detail="Service name is too long for this level.")
    try:
        with get_engine().begin() as connection:
            row = connection.execute(
                text(f"SELECT id, {parent_column + ',' if parent_column else ''} name, sort_order, is_active FROM {table} WHERE id = :id FOR UPDATE"),
                {"id": entry_id},
            ).mappings().first()
            if row is None:
                raise HTTPException(status_code=404, detail="Service not found.")
            if payload.is_active and parent_column:
                parent = connection.execute(
                    text(
                        "SELECT l2.id FROM service_level_2 AS l2 "
                        "JOIN service_level_1 AS l1 ON l1.id = l2.service_level_1_id "
                        "WHERE l2.id = :id AND l2.is_active = TRUE AND l1.is_active = TRUE"
                        if level == 3 else
                        "SELECT id FROM service_level_1 WHERE id = :id AND is_active = TRUE"
                    ),
                    {"id": row[parent_column]},
                ).first()
                if parent is None:
                    raise HTTPException(status_code=409, detail="Activate the parent service first.")
            connection.execute(
                text(f"UPDATE {table} SET name = :name, sort_order = :sort_order, is_active = :active WHERE id = :id"),
                {"id": entry_id, "name": payload.name, "sort_order": payload.sort_order,
                 "active": payload.is_active},
            )
    except IntegrityError as exc:
        raise HTTPException(status_code=409, detail="This service already exists in its parent.") from exc
    return {"id": entry_id, "parent_id": row[parent_column] if parent_column else None,
            "name": payload.name, "sort_order": payload.sort_order,
            "is_active": payload.is_active}
