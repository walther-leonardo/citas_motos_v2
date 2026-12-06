from datetime import date, datetime, time, timedelta
import json
from typing import Any
from uuid import UUID, uuid4
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import text

from app.database import get_engine
from app.booking_options import read_settings
from app.security import get_authenticated_user


router = APIRouter(
    prefix="/api/v1/appointments",
    tags=["appointments"],
    dependencies=[Depends(get_authenticated_user)],
)
LIMA_TIMEZONE = ZoneInfo("America/Lima")
BOOKED_STATUS = "scheduled"


class HoldRequest(BaseModel):
    branch_id: int = Field(gt=0)
    scheduled_date: date
    scheduled_time: time


class HoldResponse(BaseModel):
    id: str
    branch_id: int
    scheduled_date: date
    scheduled_time: time
    expires_at: datetime


class AppointmentCreateRequest(BaseModel):
    hold_id: UUID
    plate: str = Field(min_length=1, max_length=24)
    customer_name: str = Field(min_length=1, max_length=180)
    document_number: str | None = Field(default=None, max_length=24)
    phone: str = Field(min_length=1, max_length=40)
    vehicle_model: str | None = Field(default=None, max_length=120)
    vehicle_type: str | None = Field(default=None, max_length=80)
    email: str | None = Field(default=None, max_length=254)
    service_level_1_id: int = Field(gt=0)
    service_level_2_id: int = Field(gt=0)
    service_level_3_id: int = Field(gt=0)
    comments: str | None = None
    call_direction: str | None = Field(default=None, pattern="^(inbound|outbound)$")
    campaign_id: int | None = Field(default=None, gt=0)

    @field_validator("plate")
    @classmethod
    def normalize_plate(cls, value: str) -> str:
        normalized = value.strip().upper()
        if not normalized:
            raise ValueError("Plate cannot be empty.")
        return normalized

    @field_validator("customer_name", "phone")
    @classmethod
    def clean_required_text(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("This field cannot be empty.")
        return normalized

    @field_validator("document_number", "vehicle_model", "vehicle_type", "email", "comments")
    @classmethod
    def clean_optional_text(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None


class AppointmentResponse(BaseModel):
    id: int
    branch_id: int
    scheduled_date: date
    scheduled_time: time | None
    status: str
    plate: str
    customer_name: str
    document_number: str | None
    phone: str
    vehicle_model: str | None
    vehicle_type: str | None
    email: str | None
    service_level_1_snapshot: str | None
    service_level_2_snapshot: str | None
    service_level_3_snapshot: str | None
    comments: str | None
    call_direction: str | None
    campaign_id: int | None
    campaign_snapshot: str | None
    created_date: date
    created_time: time | None
    created_by_user_id: int | None


class AppointmentRescheduleRequest(BaseModel):
    hold_id: UUID




class AppointmentUpdateRequest(BaseModel):
    plate: str | None = Field(default=None, max_length=24)
    customer_name: str | None = Field(default=None, max_length=180)
    document_number: str | None = Field(default=None, max_length=24)
    phone: str | None = Field(default=None, max_length=40)
    email: str | None = Field(default=None, max_length=254)
    vehicle_model: str | None = Field(default=None, max_length=120)
    vehicle_type: str | None = Field(default=None, max_length=80)
    service_level_1_id: int | None = Field(default=None, gt=0)
    service_level_2_id: int | None = Field(default=None, gt=0)
    service_level_3_id: int | None = Field(default=None, gt=0)
    comments: str | None = None
    call_direction: str | None = Field(default=None, pattern="^(inbound|outbound)$")
    campaign_id: int | None = Field(default=None, gt=0)

    @field_validator("plate")
    @classmethod
    def normalize_optional_plate(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip().upper()
        if not normalized:
            raise ValueError("Plate cannot be empty.")
        return normalized

    @field_validator("customer_name", "phone")
    @classmethod
    def clean_optional_required_text(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip()
        if not normalized:
            raise ValueError("This field cannot be empty.")
        return normalized

    @field_validator(
        "document_number", "email", "vehicle_model", "vehicle_type", "comments"
    )
    @classmethod
    def clean_update_optional_text(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None


class AppointmentCancellationRequest(BaseModel):
    cancellation_reason: str | None = Field(default=None, max_length=500)

    @field_validator("cancellation_reason")
    @classmethod
    def clean_reason(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return value.strip() or None


class AppointmentCancellationResponse(BaseModel):
    id: int
    status: str
    cancelled_at: datetime
    cancellation_reason: str | None



class AppointmentSearchItem(BaseModel):
    id: int
    legacy_id_lg: int | None
    branch_id: int
    branch_name: str
    scheduled_date: date
    scheduled_time: time | None
    status: str
    plate: str
    customer_name: str
    document_number: str | None
    phone: str
    vehicle_model: str | None
    vehicle_type: str | None
    email: str | None
    service_level_1_snapshot: str | None
    service_level_2_snapshot: str | None
    service_level_3_snapshot: str | None
    comments: str | None
    call_direction: str | None
    campaign_id: int | None
    campaign_snapshot: str | None
    created_date: date
    created_time: time | None
    created_by_user_id: int | None
    legacy_created_by_name: str | None
    cancelled_at: datetime | None
    cancellation_reason: str | None
    rescheduled_from_appointment_id: int | None


class AppointmentSearchResponse(BaseModel):
    items: list[AppointmentSearchItem]
    total: int
    limit: int
    offset: int
    has_more: bool


def _to_time(value: str | time | None) -> time | None:
    if value is None or isinstance(value, time):
        return value

    time_text = str(value)
    hour, remainder = time_text.split(":", maxsplit=1)
    return time.fromisoformat(f"{hour.zfill(2)}:{remainder}")


def _validate_booking_date(scheduled_date: date) -> None:
    today = datetime.now(LIMA_TIMEZONE).date()
    if scheduled_date < today or scheduled_date > today + timedelta(days=14):
        raise HTTPException(
            status_code=422,
            detail="Appointment date must be today or within the next 14 days.",
        )


def _lock_branch(connection, branch_id: int) -> None:
    branch = connection.execute(
        text(
            """
            SELECT id
            FROM branches
            WHERE id = :branch_id AND is_active = TRUE
            FOR UPDATE
            """
        ),
        {"branch_id": branch_id},
    ).first()
    if branch is None:
        raise HTTPException(status_code=404, detail="Active branch not found.")


def _load_schedule_day(connection, branch_id: int, scheduled_date: date) -> dict[str, Any]:
    closure = connection.execute(
        text(
            """
            SELECT reason
            FROM branch_date_closures
            WHERE branch_id = :branch_id AND closure_date = :scheduled_date
            """
        ),
        {"branch_id": branch_id, "scheduled_date": scheduled_date},
    ).mappings().first()
    if closure is not None:
        raise HTTPException(
            status_code=409,
            detail=closure["reason"] or "Branch is closed for this date.",
        )

    version = connection.execute(
        text(
            """
            SELECT id
            FROM branch_schedule_versions
            WHERE branch_id = :branch_id
              AND valid_from <= :scheduled_date
              AND (valid_to IS NULL OR valid_to >= :scheduled_date)
            ORDER BY valid_from DESC
            LIMIT 1
            """
        ),
        {"branch_id": branch_id, "scheduled_date": scheduled_date},
    ).mappings().first()
    if version is None:
        raise HTTPException(
            status_code=409,
            detail="No schedule is configured for this branch and date.",
        )

    row = connection.execute(
        text(
            """
            SELECT is_open, CAST(opens_at AS CHAR) AS opens_at,
                   CAST(closes_at AS CHAR) AS closes_at,
                   interval_minutes, capacity_per_interval
            FROM branch_schedule_days
            WHERE schedule_version_id = :version_id
              AND weekday = :weekday
            """
        ),
        {"version_id": version["id"], "weekday": scheduled_date.isoweekday()},
    ).mappings().first()
    if row is None:
        raise HTTPException(status_code=409, detail="The branch schedule is incomplete.")
    if not row["is_open"]:
        raise HTTPException(status_code=409, detail="Branch is closed on this weekday.")

    opens_at = _to_time(row["opens_at"])
    closes_at = _to_time(row["closes_at"])
    interval_minutes = int(row["interval_minutes"])
    capacity = int(row["capacity_per_interval"])
    if (
        opens_at is None
        or closes_at is None
        or closes_at <= opens_at
        or interval_minutes not in {15, 20, 30}
        or capacity < 1
    ):
        raise HTTPException(status_code=409, detail="The branch schedule is invalid.")

    return {
        "opens_at": opens_at,
        "closes_at": closes_at,
        "interval_minutes": interval_minutes,
        "capacity": capacity,
    }


def _validate_slot(
    scheduled_date: date,
    scheduled_time: time,
    schedule: dict[str, Any],
) -> time:
    if scheduled_time.second or scheduled_time.microsecond or scheduled_time.tzinfo:
        raise HTTPException(
            status_code=422,
            detail="Appointment time must be a local time without seconds or timezone.",
        )

    interval_minutes = schedule["interval_minutes"]
    start_minutes = scheduled_time.hour * 60 + scheduled_time.minute
    opening_minutes = schedule["opens_at"].hour * 60 + schedule["opens_at"].minute
    closing_minutes = schedule["closes_at"].hour * 60 + schedule["closes_at"].minute

    if (
        start_minutes < opening_minutes
        or start_minutes >= closing_minutes
        or (start_minutes - opening_minutes) % interval_minutes != 0
        or start_minutes + interval_minutes > closing_minutes
    ):
        raise HTTPException(
            status_code=422,
            detail="Appointment time is not a valid slot in the branch schedule.",
        )

    now = datetime.now(LIMA_TIMEZONE)
    if scheduled_date == now.date() and scheduled_time <= now.time().replace(tzinfo=None):
        raise HTTPException(status_code=409, detail="This appointment time has already passed.")

    return (
        datetime.combine(scheduled_date, scheduled_time)
        + timedelta(minutes=interval_minutes)
    ).time()


def _count_occupancy(
    connection,
    branch_id: int,
    scheduled_date: date,
    start_time: time,
    end_time: time,
    excluded_hold_id: str | None = None,
) -> tuple[int, int]:
    booked = connection.execute(
        text(
            """
            SELECT COUNT(*) AS total
            FROM appointments
            WHERE branch_id = :branch_id
              AND scheduled_date = :scheduled_date
              AND scheduled_time >= :start_time
              AND scheduled_time < :end_time
              AND status = :status
            """
        ),
        {
            "branch_id": branch_id,
            "scheduled_date": scheduled_date,
            "start_time": start_time,
            "end_time": end_time,
            "status": BOOKED_STATUS,
        },
    ).scalar_one()

    hold_exclusion = " AND id <> :excluded_hold_id" if excluded_hold_id else ""
    hold_parameters = {
        "branch_id": branch_id,
        "scheduled_date": scheduled_date,
        "start_time": start_time,
        "end_time": end_time,
    }
    if excluded_hold_id:
        hold_parameters["excluded_hold_id"] = excluded_hold_id

    held = connection.execute(
        text(
            f"""
            SELECT COUNT(*) AS total
            FROM slot_holds
            WHERE branch_id = :branch_id
              AND scheduled_date = :scheduled_date
              AND scheduled_time >= :start_time
              AND scheduled_time < :end_time
              AND expires_at > CURRENT_TIMESTAMP(6)
              {hold_exclusion}
            """
        ),
        hold_parameters,
    ).scalar_one()

    return int(booked), int(held)


@router.post("/holds", response_model=HoldResponse, status_code=201)
def create_hold(
    payload: HoldRequest,
    user: dict[str, Any] = Depends(get_authenticated_user),
) -> dict[str, Any]:
    _validate_booking_date(payload.scheduled_date)
    hold_id = str(uuid4())

    with get_engine().begin() as connection:
        _lock_branch(connection, payload.branch_id)
        schedule = _load_schedule_day(connection, payload.branch_id, payload.scheduled_date)
        end_time = _validate_slot(payload.scheduled_date, payload.scheduled_time, schedule)
        booked, held = _count_occupancy(
            connection,
            payload.branch_id,
            payload.scheduled_date,
            payload.scheduled_time,
            end_time,
        )
        if booked + held >= schedule["capacity"]:
            raise HTTPException(status_code=409, detail="No spaces remain in this time slot.")

        connection.execute(
            text(
                """
                INSERT INTO slot_holds (
                    id, branch_id, scheduled_date, scheduled_time,
                    created_by_user_id, expires_at
                )
                VALUES (
                    :id, :branch_id, :scheduled_date, :scheduled_time,
                    :user_id, DATE_ADD(CURRENT_TIMESTAMP(6), INTERVAL 5 MINUTE)
                )
                """
            ),
            {
                "id": hold_id,
                "branch_id": payload.branch_id,
                "scheduled_date": payload.scheduled_date,
                "scheduled_time": payload.scheduled_time,
                "user_id": user["id"],
            },
        )
        hold = connection.execute(
            text(
                """
                SELECT id, branch_id, scheduled_date, scheduled_time, expires_at
                FROM slot_holds
                WHERE id = :id
                """
            ),
            {"id": hold_id},
        ).mappings().one()

    return {
        "id": hold["id"],
        "branch_id": int(hold["branch_id"]),
        "scheduled_date": hold["scheduled_date"],
        "scheduled_time": _to_time(hold["scheduled_time"]),
        "expires_at": hold["expires_at"],
    }


@router.delete("/holds/{hold_id}", status_code=204)
def release_hold(
    hold_id: str,
    user: dict[str, Any] = Depends(get_authenticated_user),
) -> None:
    with get_engine().begin() as connection:
        result = connection.execute(
            text(
                """
                DELETE FROM slot_holds
                WHERE id = :hold_id AND created_by_user_id = :user_id
                """
            ),
            {"hold_id": hold_id, "user_id": user["id"]},
        )
        if result.rowcount == 0:
            raise HTTPException(status_code=404, detail="Hold not found.")


@router.post(
    "/{appointment_id}/cancel",
    response_model=AppointmentCancellationResponse,
)
def cancel_appointment(
    appointment_id: int,
    payload: AppointmentCancellationRequest,
    user: dict[str, Any] = Depends(get_authenticated_user),
) -> dict[str, Any]:
    with get_engine().begin() as connection:
        appointment = connection.execute(
            text(
                """
                SELECT id, branch_id, scheduled_date, scheduled_time, status
                FROM appointments
                WHERE id = :appointment_id
                FOR UPDATE
                """
            ),
            {"appointment_id": appointment_id},
        ).mappings().first()
        if appointment is None:
            raise HTTPException(status_code=404, detail="Appointment not found.")
        if appointment["status"] != BOOKED_STATUS:
            raise HTTPException(
                status_code=409,
                detail="Only scheduled appointments can be cancelled.",
            )

        connection.execute(
            text("SELECT id FROM branches WHERE id = :branch_id FOR UPDATE"),
            {"branch_id": appointment["branch_id"]},
        )
        connection.execute(
            text(
                """
                UPDATE appointments
                SET status = 'cancelled',
                    cancelled_at = CURRENT_TIMESTAMP(6),
                    cancellation_reason = :reason,
                    cancelled_by_user_id = :user_id,
                    updated_at = CURRENT_TIMESTAMP(6),
                    updated_by_user_id = :user_id
                WHERE id = :appointment_id
                """
            ),
            {
                "reason": payload.cancellation_reason,
                "user_id": user["id"],
                "appointment_id": appointment_id,
            },
        )
        connection.execute(
            text(
                """
                INSERT INTO appointment_audit (
                    appointment_id, actor_user_id, action_type,
                    previous_values, new_values
                )
                VALUES (
                    :appointment_id, :actor_user_id, 'cancelled',
                    :previous_values, :new_values
                )
                """
            ),
            {
                "appointment_id": appointment_id,
                "actor_user_id": user["id"],
                "previous_values": json.dumps(
                    {
                        "status": BOOKED_STATUS,
                        "scheduled_date": appointment["scheduled_date"].isoformat(),
                        "scheduled_time": (_to_time(appointment["scheduled_time"]).isoformat()
                                           if appointment["scheduled_time"] is not None else None),
                    }
                ),
                "new_values": json.dumps(
                    {
                        "status": "cancelled",
                        "cancellation_reason": payload.cancellation_reason,
                    },
                    ensure_ascii=False,
                ),
            },
        )
        cancelled = connection.execute(
            text(
                """
                SELECT id, status, cancelled_at, cancellation_reason
                FROM appointments
                WHERE id = :appointment_id
                """
            ),
            {"appointment_id": appointment_id},
        ).mappings().one()

    return {
        "id": int(cancelled["id"]),
        "status": cancelled["status"],
        "cancelled_at": cancelled["cancelled_at"],
        "cancellation_reason": cancelled["cancellation_reason"],
    }


@router.post("", response_model=AppointmentResponse, status_code=201)
def create_appointment(
    payload: AppointmentCreateRequest,
    user: dict[str, Any] = Depends(get_authenticated_user),
) -> dict[str, Any]:
    now = datetime.now(LIMA_TIMEZONE)
    hold_id = str(payload.hold_id)

    with get_engine().begin() as connection:
        hold = connection.execute(
            text(
                """
                SELECT id, branch_id, scheduled_date,
                       CAST(scheduled_time AS CHAR) AS scheduled_time
                FROM slot_holds
                WHERE id = :hold_id
                  AND created_by_user_id = :user_id
                  AND expires_at > CURRENT_TIMESTAMP(6)
                FOR UPDATE
                """
            ),
            {"hold_id": hold_id, "user_id": user["id"]},
        ).mappings().first()
        if hold is None:
            raise HTTPException(
                status_code=409,
                detail="The temporary reservation expired or is no longer available.",
            )

        branch_id = int(hold["branch_id"])
        scheduled_date = hold["scheduled_date"]
        scheduled_time = _to_time(hold["scheduled_time"])
        if scheduled_time is None:
            raise HTTPException(status_code=409, detail="The temporary reservation is invalid.")

        _validate_booking_date(scheduled_date)
        _lock_branch(connection, branch_id)
        hold_still_valid = connection.execute(
            text(
                """
                SELECT expires_at > CURRENT_TIMESTAMP(6)
                FROM slot_holds
                WHERE id = :hold_id
                """
            ),
            {"hold_id": hold_id},
        ).scalar_one()
        if not hold_still_valid:
            raise HTTPException(
                status_code=409,
                detail="The temporary reservation expired. Select the time again.",
            )

        schedule = _load_schedule_day(connection, branch_id, scheduled_date)
        end_time = _validate_slot(scheduled_date, scheduled_time, schedule)
        booked, other_holds = _count_occupancy(
            connection,
            branch_id,
            scheduled_date,
            scheduled_time,
            end_time,
            excluded_hold_id=hold_id,
        )
        if booked + other_holds >= schedule["capacity"]:
            raise HTTPException(
                status_code=409,
                detail="The time slot filled up. Select another available time.",
            )

        service = connection.execute(
            text(
                """
                SELECT l1.name AS level_1_name,
                       l2.name AS level_2_name,
                       l3.name AS level_3_name
                FROM service_level_3 AS l3
                JOIN service_level_2 AS l2 ON l2.id = l3.service_level_2_id
                JOIN service_level_1 AS l1 ON l1.id = l2.service_level_1_id
                WHERE l1.id = :level_1_id
                  AND l2.id = :level_2_id
                  AND l3.id = :level_3_id
                  AND l1.is_active = TRUE
                  AND l2.is_active = TRUE
                  AND l3.is_active = TRUE
                """
            ),
            {
                "level_1_id": payload.service_level_1_id,
                "level_2_id": payload.service_level_2_id,
                "level_3_id": payload.service_level_3_id,
            },
        ).mappings().first()
        if service is None:
            raise HTTPException(
                status_code=422,
                detail="Selected service levels are invalid or no longer active.",
            )

        settings = read_settings(connection)
        if settings["require_call_direction"] and payload.call_direction is None:
            raise HTTPException(status_code=422, detail="Selecciona el origen de la llamada.")
        if settings["require_campaign"] and payload.campaign_id is None:
            raise HTTPException(status_code=422, detail="Selecciona una campaña.")
        campaign_name = None
        if payload.campaign_id is not None:
            campaign_name = connection.execute(
                text("SELECT name FROM campaigns WHERE id = :id AND is_active = TRUE"),
                {"id": payload.campaign_id},
            ).scalar_one_or_none()
            if campaign_name is None:
                raise HTTPException(status_code=422, detail="La campaña ya no está activa.")

        result = connection.execute(
            text(
                """
                INSERT INTO appointments (
                    branch_id, scheduled_date, scheduled_time, status,
                    plate, customer_name, document_number, phone, email,
                    vehicle_model, vehicle_type,
                    service_level_3_id,
                    service_level_1_snapshot, service_level_2_snapshot,
                    service_level_3_snapshot, comments,
                    call_direction, campaign_id, campaign_snapshot,
                    created_date, created_time, created_by_user_id
                )
                VALUES (
                    :branch_id, :scheduled_date, :scheduled_time, :status,
                    :plate, :customer_name, :document_number, :phone, :email,
                    :vehicle_model, :vehicle_type,
                    :service_level_3_id,
                    :level_1_name, :level_2_name, :level_3_name, :comments,
                    :call_direction, :campaign_id, :campaign_snapshot,
                    :created_date, :created_time, :created_by_user_id
                )
                """
            ),
            {
                "branch_id": branch_id,
                "scheduled_date": scheduled_date,
                "scheduled_time": scheduled_time,
                "status": BOOKED_STATUS,
                "plate": payload.plate,
                "customer_name": payload.customer_name,
                "document_number": payload.document_number,
                "phone": payload.phone,
                "email": payload.email,
                "vehicle_model": payload.vehicle_model,
                "vehicle_type": payload.vehicle_type,
                "service_level_3_id": payload.service_level_3_id,
                "level_1_name": service["level_1_name"],
                "level_2_name": service["level_2_name"],
                "level_3_name": service["level_3_name"],
                "comments": payload.comments,
                "call_direction": payload.call_direction,
                "campaign_id": payload.campaign_id,
                "campaign_snapshot": campaign_name,
                "created_date": now.date(),
                "created_time": now.time().replace(tzinfo=None),
                "created_by_user_id": user["id"],
            },
        )
        appointment_id = int(result.lastrowid)
        connection.execute(
            text(
                """
                INSERT INTO appointment_audit (
                    appointment_id, actor_user_id, action_type,
                    previous_values, new_values
                )
                VALUES (
                    :appointment_id, :actor_user_id, 'created',
                    NULL, :new_values
                )
                """
            ),
            {
                "appointment_id": appointment_id,
                "actor_user_id": user["id"],
                "new_values": json.dumps(
                    {
                        "branch_id": branch_id,
                        "scheduled_date": scheduled_date.isoformat(),
                        "scheduled_time": scheduled_time.isoformat(),
                        "status": BOOKED_STATUS,
                        "plate": payload.plate,
                        "customer_name": payload.customer_name,
                        "document_number": payload.document_number,
                        "phone": payload.phone,
                        "service_level_1": service["level_1_name"],
                        "service_level_2": service["level_2_name"],
                        "service_level_3": service["level_3_name"],
                        "call_direction": payload.call_direction,
                        "campaign": campaign_name,
                    },
                    ensure_ascii=False,
                ),
            },
        )
        connection.execute(
            text("DELETE FROM slot_holds WHERE id = :hold_id"),
            {"hold_id": hold_id},
        )

        appointment = connection.execute(
            text(
                """
                SELECT id, branch_id, scheduled_date,
                       CAST(scheduled_time AS CHAR) AS scheduled_time,
                       status, plate, customer_name, document_number, phone, email,
                       vehicle_model, vehicle_type,
                       service_level_1_snapshot, service_level_2_snapshot,
                       service_level_3_snapshot, comments,
                        call_direction, campaign_id, campaign_snapshot, created_date,
                       CAST(created_time AS CHAR) AS created_time,
                       created_by_user_id
                FROM appointments
                WHERE id = :appointment_id
                """
            ),
            {"appointment_id": appointment_id},
        ).mappings().one()

    return {
        **dict(appointment),
        "id": int(appointment["id"]),
        "branch_id": int(appointment["branch_id"]),
        "scheduled_time": _to_time(appointment["scheduled_time"]),
        "created_time": _to_time(appointment["created_time"]),
        "created_by_user_id": int(appointment["created_by_user_id"]),
    }



@router.get("/search", response_model=AppointmentSearchResponse)
def search_appointments(
    query: str = Query(min_length=2, max_length=180),
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
) -> dict[str, Any]:
    search_text = query.strip()
    if len(search_text) < 2:
        raise HTTPException(status_code=422, detail="Search text must contain at least 2 characters.")

    escaped_text = search_text.replace("!", "!!").replace("%", "!%").replace("_", "!_")
    pattern = f"%{escaped_text}%"

    where_clause = """
        (
            LOWER(COALESCE(plate, '')) LIKE LOWER(:pattern) ESCAPE '!'
            OR LOWER(COALESCE(customer_name, '')) LIKE LOWER(:pattern) ESCAPE '!'
            OR LOWER(COALESCE(document_number, legacy_document_number_raw, '')) LIKE LOWER(:pattern) ESCAPE '!'
            OR LOWER(COALESCE(phone, '')) LIKE LOWER(:pattern) ESCAPE '!'
        )
    """

    with get_engine().connect() as connection:
        total = connection.execute(
            text(f"SELECT COUNT(*) FROM appointments WHERE {where_clause}"),
            {"pattern": pattern},
        ).scalar_one()

        rows = connection.execute(
            text(
                f"""
                SELECT a.id, a.legacy_id_lg, a.branch_id, b.name AS branch_name,
                       a.scheduled_date, CAST(a.scheduled_time AS CHAR) AS scheduled_time,
                       a.status, a.plate, a.customer_name,
                       COALESCE(a.document_number, a.legacy_document_number_raw) AS document_number,
                       a.phone, a.email, a.vehicle_model, a.vehicle_type,
                       a.service_level_1_snapshot, a.service_level_2_snapshot,
                       a.service_level_3_snapshot, a.comments,
                        a.call_direction, a.campaign_id, a.campaign_snapshot, a.created_date,
                       CAST(a.created_time AS CHAR) AS created_time,
                       a.created_by_user_id, a.legacy_created_by_name,
                       a.cancelled_at, a.cancellation_reason,
                       a.rescheduled_from_appointment_id
                FROM appointments AS a
                JOIN branches AS b ON b.id = a.branch_id
                WHERE
                    (
                        LOWER(COALESCE(a.plate, '')) LIKE LOWER(:pattern) ESCAPE '!'
                        OR LOWER(COALESCE(a.customer_name, '')) LIKE LOWER(:pattern) ESCAPE '!'
                        OR LOWER(COALESCE(a.document_number, a.legacy_document_number_raw, '')) LIKE LOWER(:pattern) ESCAPE '!'
                        OR LOWER(COALESCE(a.phone, '')) LIKE LOWER(:pattern) ESCAPE '!'
                    )
                ORDER BY a.created_date DESC, a.id DESC
                LIMIT :limit OFFSET :offset
                """
            ),
            {"pattern": pattern, "limit": limit, "offset": offset},
        ).mappings().all()

    items = []
    for row in rows:
        item = dict(row)
        item["id"] = int(item["id"])
        item["branch_id"] = int(item["branch_id"])
        if item["legacy_id_lg"] is not None:
            item["legacy_id_lg"] = int(item["legacy_id_lg"])
        item["scheduled_time"] = _to_time(item["scheduled_time"])
        item["created_time"] = _to_time(item["created_time"])
        if item["created_by_user_id"] is not None:
            item["created_by_user_id"] = int(item["created_by_user_id"])
        if item["rescheduled_from_appointment_id"] is not None:
            item["rescheduled_from_appointment_id"] = int(item["rescheduled_from_appointment_id"])
        items.append(item)

    return {
        "items": items,
        "total": int(total),
        "limit": limit,
        "offset": offset,
        "has_more": offset + len(items) < int(total),
    }


@router.post(
    "/{appointment_id}/reschedule",
    response_model=AppointmentResponse,
    status_code=201,
)
def reschedule_appointment(
    appointment_id: int,
    payload: AppointmentRescheduleRequest,
    user: dict[str, Any] = Depends(get_authenticated_user),
) -> dict[str, Any]:
    now = datetime.now(LIMA_TIMEZONE)
    hold_id = str(payload.hold_id)

    with get_engine().begin() as connection:
        hold = connection.execute(
            text(
                """
                SELECT id, branch_id, scheduled_date,
                       CAST(scheduled_time AS CHAR) AS scheduled_time
                FROM slot_holds
                WHERE id = :hold_id
                  AND created_by_user_id = :user_id
                  AND expires_at > CURRENT_TIMESTAMP(6)
                FOR UPDATE
                """
            ),
            {"hold_id": hold_id, "user_id": user["id"]},
        ).mappings().first()
        if hold is None:
            raise HTTPException(
                status_code=409,
                detail="The temporary reservation expired or is no longer available.",
            )

        original_branch_id = connection.execute(
            text(
                "SELECT branch_id FROM appointments WHERE id = :appointment_id"
            ),
            {"appointment_id": appointment_id},
        ).scalar_one_or_none()
        if original_branch_id is None:
            raise HTTPException(status_code=404, detail="Appointment not found.")

        target_branch_id = int(hold["branch_id"])
        original_branch_id = int(original_branch_id)
        for branch_id in sorted({original_branch_id, target_branch_id}):
            branch = connection.execute(
                text(
                    """
                    SELECT id, is_active
                    FROM branches
                    WHERE id = :branch_id
                    FOR UPDATE
                    """
                ),
                {"branch_id": branch_id},
            ).mappings().first()
            if branch is None:
                raise HTTPException(status_code=404, detail="Branch not found.")
            if branch_id == target_branch_id and not branch["is_active"]:
                raise HTTPException(status_code=404, detail="Active destination branch not found.")

        original = connection.execute(
            text(
                """
                SELECT id, branch_id, scheduled_date,
                       CAST(scheduled_time AS CHAR) AS scheduled_time,
                       status, plate, customer_name, document_number, phone, email,
                       vehicle_model, vehicle_type, legacy_nveh, service_level_3_id,
                       service_level_1_snapshot, service_level_2_snapshot,
                       service_level_3_snapshot, comments, call_direction, campaign_id, campaign_snapshot,
                        legacy_created_by_name
                FROM appointments
                WHERE id = :appointment_id
                FOR UPDATE
                """
            ),
            {"appointment_id": appointment_id},
        ).mappings().first()
        if original is None:
            raise HTTPException(status_code=404, detail="Appointment not found.")
        if int(original["branch_id"]) != original_branch_id:
            raise HTTPException(
                status_code=409,
                detail="The appointment changed while it was being rescheduled. Try again.",
            )
        if original["status"] != BOOKED_STATUS:
            raise HTTPException(
                status_code=409,
                detail="Only scheduled appointments can be rescheduled.",
            )

        hold_is_valid = connection.execute(
            text(
                """
                SELECT expires_at > CURRENT_TIMESTAMP(6)
                FROM slot_holds
                WHERE id = :hold_id
                """
            ),
            {"hold_id": hold_id},
        ).scalar_one()
        if not hold_is_valid:
            raise HTTPException(
                status_code=409,
                detail="The temporary reservation expired. Select the time again.",
            )

        scheduled_date = hold["scheduled_date"]
        scheduled_time = _to_time(hold["scheduled_time"])
        if scheduled_time is None:
            raise HTTPException(status_code=409, detail="The temporary reservation is invalid.")
        _validate_booking_date(scheduled_date)

        original_time = _to_time(original["scheduled_time"])
        if (
            original_branch_id == target_branch_id
            and original["scheduled_date"] == scheduled_date
            and original_time == scheduled_time
        ):
            raise HTTPException(
                status_code=422,
                detail="Choose a different date, time, or branch to reschedule.",
            )

        schedule = _load_schedule_day(connection, target_branch_id, scheduled_date)
        end_time = _validate_slot(scheduled_date, scheduled_time, schedule)
        booked, other_holds = _count_occupancy(
            connection,
            target_branch_id,
            scheduled_date,
            scheduled_time,
            end_time,
            excluded_hold_id=hold_id,
        )
        if booked + other_holds >= schedule["capacity"]:
            raise HTTPException(
                status_code=409,
                detail="The time slot filled up. Select another available time.",
            )

        insert_result = connection.execute(
            text(
                """
                INSERT INTO appointments (
                    branch_id, scheduled_date, scheduled_time, status,
                    plate, customer_name, document_number, phone, email,
                    vehicle_model, vehicle_type, legacy_nveh, service_level_3_id,
                    service_level_1_snapshot, service_level_2_snapshot,
                    service_level_3_snapshot, comments,
                    call_direction, campaign_id, campaign_snapshot,
                    created_date, created_time, created_by_user_id,
                    legacy_created_by_name, rescheduled_from_appointment_id
                )
                VALUES (
                    :branch_id, :scheduled_date, :scheduled_time, :status,
                    :plate, :customer_name, :document_number, :phone, :email,
                    :vehicle_model, :vehicle_type, :legacy_nveh, :service_level_3_id,
                    :service_level_1_snapshot, :service_level_2_snapshot,
                    :service_level_3_snapshot, :comments,
                    :call_direction, :campaign_id, :campaign_snapshot,
                    :created_date, :created_time, :created_by_user_id,
                    NULL, :rescheduled_from_appointment_id
                )
                """
            ),
            {
                "branch_id": target_branch_id,
                "scheduled_date": scheduled_date,
                "scheduled_time": scheduled_time,
                "status": BOOKED_STATUS,
                "plate": original["plate"],
                "customer_name": original["customer_name"],
                "document_number": original["document_number"],
                "phone": original["phone"],
                "email": original["email"],
                "vehicle_model": original["vehicle_model"],
                "vehicle_type": original["vehicle_type"],
                "legacy_nveh": original["legacy_nveh"],
                "service_level_3_id": original["service_level_3_id"],
                "service_level_1_snapshot": original["service_level_1_snapshot"],
                "service_level_2_snapshot": original["service_level_2_snapshot"],
                "service_level_3_snapshot": original["service_level_3_snapshot"],
                "comments": original["comments"],
                "call_direction": original["call_direction"],
                "campaign_id": original["campaign_id"],
                "campaign_snapshot": original["campaign_snapshot"],
                "created_date": now.date(),
                "created_time": now.time().replace(tzinfo=None),
                "created_by_user_id": user["id"],
                "rescheduled_from_appointment_id": appointment_id,
            },
        )
        new_appointment_id = int(insert_result.lastrowid)

        previous_values = {
            "status": BOOKED_STATUS,
            "branch_id": original_branch_id,
            "scheduled_date": original["scheduled_date"].isoformat(),
            "scheduled_time": original_time.isoformat() if original_time else None,
        }
        new_values = {
            "status": "rescheduled",
            "rescheduled_to_appointment_id": new_appointment_id,
            "branch_id": target_branch_id,
            "scheduled_date": scheduled_date.isoformat(),
            "scheduled_time": scheduled_time.isoformat(),
        }

        connection.execute(
            text(
                """
                UPDATE appointments
                SET status = 'rescheduled',
                    updated_at = CURRENT_TIMESTAMP(6),
                    updated_by_user_id = :user_id
                WHERE id = :appointment_id
                """
            ),
            {"user_id": user["id"], "appointment_id": appointment_id},
        )
        connection.execute(
            text(
                """
                INSERT INTO appointment_audit (
                    appointment_id, actor_user_id, action_type,
                    previous_values, new_values
                )
                VALUES (
                    :appointment_id, :actor_user_id, 'rescheduled',
                    :previous_values, :new_values
                )
                """
            ),
            {
                "appointment_id": appointment_id,
                "actor_user_id": user["id"],
                "previous_values": json.dumps(previous_values),
                "new_values": json.dumps(new_values),
            },
        )
        connection.execute(
            text(
                """
                INSERT INTO appointment_audit (
                    appointment_id, actor_user_id, action_type,
                    previous_values, new_values
                )
                VALUES (
                    :appointment_id, :actor_user_id, 'rescheduled',
                    NULL, :new_values
                )
                """
            ),
            {
                "appointment_id": new_appointment_id,
                "actor_user_id": user["id"],
                "new_values": json.dumps(
                    {
                        **new_values,
                        "status": BOOKED_STATUS,
                        "rescheduled_from_appointment_id": appointment_id,
                    }
                ),
            },
        )
        connection.execute(
            text("DELETE FROM slot_holds WHERE id = :hold_id"),
            {"hold_id": hold_id},
        )

        appointment = connection.execute(
            text(
                """
                SELECT id, branch_id, scheduled_date,
                       CAST(scheduled_time AS CHAR) AS scheduled_time,
                       status, plate, customer_name, document_number, phone, email,
                       vehicle_model, vehicle_type,
                       service_level_1_snapshot, service_level_2_snapshot,
                       service_level_3_snapshot, comments,
                        call_direction, campaign_id, campaign_snapshot, created_date,
                       CAST(created_time AS CHAR) AS created_time,
                       created_by_user_id
                FROM appointments
                WHERE id = :appointment_id
                """
            ),
            {"appointment_id": new_appointment_id},
        ).mappings().one()

    return {
        **dict(appointment),
        "id": int(appointment["id"]),
        "branch_id": int(appointment["branch_id"]),
        "scheduled_time": _to_time(appointment["scheduled_time"]),
        "created_time": _to_time(appointment["created_time"]),
        "created_by_user_id": int(appointment["created_by_user_id"]),
    }


@router.patch("/{appointment_id}", response_model=AppointmentResponse)
def update_appointment(
    appointment_id: int,
    payload: AppointmentUpdateRequest,
    user: dict[str, Any] = Depends(get_authenticated_user),
) -> dict[str, Any]:
    updates = payload.model_dump(exclude_unset=True)
    if not updates:
        raise HTTPException(status_code=422, detail="Provide at least one field to update.")

    required_fields = {"plate", "customer_name", "phone"}
    for field_name in required_fields.intersection(updates):
        if updates[field_name] is None:
            raise HTTPException(status_code=422, detail=f"{field_name} cannot be empty.")

    service_fields = {"service_level_1_id", "service_level_2_id", "service_level_3_id"}
    provided_service_fields = service_fields.intersection(updates)
    if provided_service_fields and provided_service_fields != service_fields:
        raise HTTPException(
            status_code=422,
            detail="Provide all three service level IDs together.",
        )

    column_updates = {key: value for key, value in updates.items() if key not in service_fields}
    if provided_service_fields:
        with get_engine().connect() as connection:
            service = connection.execute(
                text(
                    """
                    SELECT l1.name AS level_1_name,
                           l2.name AS level_2_name,
                           l3.name AS level_3_name
                    FROM service_level_3 AS l3
                    JOIN service_level_2 AS l2 ON l2.id = l3.service_level_2_id
                    JOIN service_level_1 AS l1 ON l1.id = l2.service_level_1_id
                    WHERE l1.id = :level_1_id
                      AND l2.id = :level_2_id
                      AND l3.id = :level_3_id
                      AND l1.is_active = TRUE
                      AND l2.is_active = TRUE
                      AND l3.is_active = TRUE
                    """
                ),
                {
                    "level_1_id": updates["service_level_1_id"],
                    "level_2_id": updates["service_level_2_id"],
                    "level_3_id": updates["service_level_3_id"],
                },
            ).mappings().first()
        if service is None:
            raise HTTPException(
                status_code=422,
                detail="Selected service levels are invalid or no longer active.",
            )
        column_updates.update(
            {
                "service_level_3_id": updates["service_level_3_id"],
                "service_level_1_snapshot": service["level_1_name"],
                "service_level_2_snapshot": service["level_2_name"],
                "service_level_3_snapshot": service["level_3_name"],
            }
        )

    with get_engine().begin() as connection:
        original = connection.execute(
            text(
                """
                SELECT id, branch_id, scheduled_date,
                       CAST(scheduled_time AS CHAR) AS scheduled_time,
                       status, plate, customer_name,
                        COALESCE(document_number, legacy_document_number_raw) AS document_number,
                        phone, email,
                       vehicle_model, vehicle_type, service_level_3_id,
                       service_level_1_snapshot, service_level_2_snapshot,
                       service_level_3_snapshot, comments,
                        call_direction, campaign_id, campaign_snapshot, created_date,
                       CAST(created_time AS CHAR) AS created_time,
                       created_by_user_id
                FROM appointments
                WHERE id = :appointment_id
                FOR UPDATE
                """
            ),
            {"appointment_id": appointment_id},
        ).mappings().first()
        if original is None:
            raise HTTPException(status_code=404, detail="Appointment not found.")

        settings = read_settings(connection)
        if "call_direction" in updates and settings["require_call_direction"] and updates["call_direction"] is None:
            raise HTTPException(status_code=422, detail="El origen de llamada es obligatorio.")
        if "campaign_id" in updates:
            campaign_id = updates["campaign_id"]
            if campaign_id is None:
                if settings["require_campaign"]:
                    raise HTTPException(status_code=422, detail="La campaña es obligatoria.")
                column_updates["campaign_snapshot"] = None
            elif campaign_id == original["campaign_id"]:
                column_updates["campaign_snapshot"] = original["campaign_snapshot"]
            else:
                campaign_name = connection.execute(
                    text("SELECT name FROM campaigns WHERE id = :id AND is_active = TRUE"),
                    {"id": campaign_id},
                ).scalar_one_or_none()
                if campaign_name is None:
                    raise HTTPException(status_code=422, detail="La campaña ya no está activa.")
                column_updates["campaign_snapshot"] = campaign_name

        previous_values = {column: original[column] for column in column_updates}
        new_values = dict(column_updates)
        assignments = [f"{column} = :{column}" for column in column_updates]
        assignments.extend(
            [
                "updated_at = CURRENT_TIMESTAMP(6)",
                "updated_by_user_id = :updated_by_user_id",
            ]
        )
        connection.execute(
            text(
                f"""
                UPDATE appointments
                SET {", ".join(assignments)}
                WHERE id = :appointment_id
                """
            ),
            {
                **column_updates,
                "updated_by_user_id": user["id"],
                "appointment_id": appointment_id,
            },
        )
        connection.execute(
            text(
                """
                INSERT INTO appointment_audit (
                    appointment_id, actor_user_id, action_type,
                    previous_values, new_values
                )
                VALUES (
                    :appointment_id, :actor_user_id, 'updated',
                    :previous_values, :new_values
                )
                """
            ),
            {
                "appointment_id": appointment_id,
                "actor_user_id": user["id"],
                "previous_values": json.dumps(previous_values, ensure_ascii=False, default=str),
                "new_values": json.dumps(new_values, ensure_ascii=False, default=str),
            },
        )
        appointment = connection.execute(
            text(
                """
                SELECT id, branch_id, scheduled_date,
                       CAST(scheduled_time AS CHAR) AS scheduled_time,
                       status, plate, customer_name, document_number, phone, email,
                       vehicle_model, vehicle_type,
                       service_level_1_snapshot, service_level_2_snapshot,
                       service_level_3_snapshot, comments,
                        call_direction, campaign_id, campaign_snapshot, created_date,
                       CAST(created_time AS CHAR) AS created_time,
                       created_by_user_id
                FROM appointments
                WHERE id = :appointment_id
                """
            ),
            {"appointment_id": appointment_id},
        ).mappings().one()

    result = dict(appointment)
    result["id"] = int(result["id"])
    result["branch_id"] = int(result["branch_id"])
    result["scheduled_time"] = _to_time(result["scheduled_time"])
    result["created_time"] = _to_time(result["created_time"])
    if result["created_by_user_id"] is not None:
        result["created_by_user_id"] = int(result["created_by_user_id"])
    return result
