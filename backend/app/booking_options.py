from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Response
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.database import get_engine
from app.security import get_authenticated_user, require_roles

options_router = APIRouter(prefix="/api/v1/booking-options", tags=["booking options"],
                           dependencies=[Depends(get_authenticated_user)])
admin_router = APIRouter(prefix="/api/v1/admin/booking-options", tags=["booking administration"],
                         dependencies=[Depends(require_roles("supervisor", "superadmin"))])


class Campaign(BaseModel):
    id: int
    name: str
    sort_order: int
    is_active: bool


class Settings(BaseModel):
    require_call_direction: bool
    require_campaign: bool


class BookingOptions(Settings):
    campaigns: list[Campaign]


class CampaignInput(BaseModel):
    name: str = Field(min_length=1, max_length=160)
    sort_order: int = Field(default=0, ge=0, le=65535)

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("Campaign name cannot be empty.")
        return normalized


def read_settings(connection) -> dict[str, Any]:
    row = connection.execute(
        text("SELECT require_call_direction, require_campaign FROM booking_settings WHERE id = 1")
    ).mappings().first()
    if row is None:
        raise HTTPException(status_code=503, detail="Booking settings have not been configured.")
    return dict(row)


@options_router.get("", response_model=BookingOptions)
def get_booking_options() -> dict[str, Any]:
    with get_engine().connect() as connection:
        settings = read_settings(connection)
        campaigns = connection.execute(text("""
            SELECT id, name, sort_order, is_active FROM campaigns
            WHERE is_active = TRUE ORDER BY sort_order, id
        """)).mappings().all()
    return {**settings, "campaigns": [dict(row) for row in campaigns]}


@admin_router.get("", response_model=BookingOptions)
def get_admin_options() -> dict[str, Any]:
    with get_engine().connect() as connection:
        settings = read_settings(connection)
        campaigns = connection.execute(text("""
            SELECT id, name, sort_order, is_active FROM campaigns
            ORDER BY sort_order, id
        """)).mappings().all()
    return {**settings, "campaigns": [dict(row) for row in campaigns]}


@admin_router.put("/settings", response_model=Settings)
def update_settings(payload: Settings) -> Settings:
    with get_engine().begin() as connection:
        if payload.require_campaign:
            active_count = connection.execute(
                text("SELECT COUNT(*) FROM campaigns WHERE is_active = TRUE")
            ).scalar_one()
            if not active_count:
                raise HTTPException(status_code=422, detail="Agrega una campaña activa antes de hacerla obligatoria.")
        updated = connection.execute(text("""
            UPDATE booking_settings SET require_call_direction = :direction,
                require_campaign = :campaign WHERE id = 1
        """), {"direction": payload.require_call_direction, "campaign": payload.require_campaign})
        if not updated.rowcount:
            raise HTTPException(status_code=503, detail="Booking settings have not been configured.")
    return payload


@admin_router.post("/campaigns", response_model=Campaign, status_code=201)
def create_campaign(payload: CampaignInput) -> dict[str, Any]:
    try:
        with get_engine().begin() as connection:
            result = connection.execute(text("""
                INSERT INTO campaigns (name, sort_order, is_active)
                VALUES (:name, :sort_order, TRUE)
            """), payload.model_dump())
            campaign_id = int(result.lastrowid)
    except IntegrityError as exc:
        raise HTTPException(status_code=409, detail="Campaign name already exists. Reactivate the existing campaign.") from exc
    return {"id": campaign_id, **payload.model_dump(), "is_active": True}


@admin_router.put("/campaigns/{campaign_id}", response_model=Campaign)
def update_campaign(campaign_id: int, payload: CampaignInput) -> dict[str, Any]:
    try:
        with get_engine().begin() as connection:
            current = connection.execute(text(
                "SELECT id, is_active FROM campaigns WHERE id = :id FOR UPDATE"
            ), {"id": campaign_id}).mappings().first()
            if current is None:
                raise HTTPException(status_code=404, detail="Campaign not found.")
            connection.execute(text("""
                UPDATE campaigns SET name = :name, sort_order = :sort_order WHERE id = :id
            """), {**payload.model_dump(), "id": campaign_id})
    except IntegrityError as exc:
        raise HTTPException(status_code=409, detail="Campaign name already exists.") from exc
    return {"id": campaign_id, **payload.model_dump(), "is_active": bool(current["is_active"])}


@admin_router.patch("/campaigns/{campaign_id}/active", response_model=Campaign)
def set_campaign_active(campaign_id: int, active: bool) -> dict[str, Any]:
    with get_engine().begin() as connection:
        current = connection.execute(text("""
            SELECT id, name, sort_order, is_active FROM campaigns WHERE id = :id FOR UPDATE
        """), {"id": campaign_id}).mappings().first()
        if current is None:
            raise HTTPException(status_code=404, detail="Campaign not found.")
        if not active:
            _guard_last_active_campaign(connection, campaign_id)
        connection.execute(text("UPDATE campaigns SET is_active = :active WHERE id = :id"),
                           {"active": active, "id": campaign_id})
    return {**dict(current), "is_active": active}


def _guard_last_active_campaign(connection, campaign_id: int) -> None:
    settings = read_settings(connection)
    if not settings["require_campaign"]:
        return
    count = connection.execute(
        text("SELECT COUNT(*) FROM campaigns WHERE is_active = TRUE AND id <> :id"),
        {"id": campaign_id},
    ).scalar_one()
    if count == 0:
        raise HTTPException(
            status_code=422,
            detail="Activa otra campaña o desactiva la obligatoriedad antes de retirar la última.",
        )


@admin_router.delete("/campaigns/{campaign_id}", status_code=204)
def remove_campaign(campaign_id: int) -> Response:
    with get_engine().begin() as connection:
        _guard_last_active_campaign(connection, campaign_id)
        updated = connection.execute(text(
            "UPDATE campaigns SET is_active = FALSE WHERE id = :id"
        ), {"id": campaign_id})
        if not updated.rowcount:
            raise HTTPException(status_code=404, detail="Campaign not found.")
    return Response(status_code=204)
