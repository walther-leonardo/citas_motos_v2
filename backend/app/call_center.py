from datetime import date, datetime, time
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from sqlalchemy import text

from app.database import get_engine
from app.security import get_authenticated_api_client


router = APIRouter(
    prefix="/api/v1/integrations/call-center",
    tags=["call center integration"],
    dependencies=[Depends(get_authenticated_api_client)],
)


class CallCenterAppointment(BaseModel):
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
    email: str | None
    vehicle_model: str | None
    vehicle_type: str | None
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
    cancelled_by_user_id: int | None
    rescheduled_from_appointment_id: int | None
    updated_at: datetime | None
    updated_by_user_id: int | None


class CallCenterAppointmentPage(BaseModel):
    items: list[CallCenterAppointment]
    total: int
    limit: int
    offset: int
    has_more: bool


@router.get("/appointments", response_model=CallCenterAppointmentPage)
def list_call_center_appointments(
    created_from: date | None = Query(default=None, description="Filter by appointment creation date, inclusive."),
    created_to: date | None = Query(default=None, description="Filter by appointment creation date, inclusive."),
    scheduled_from: date | None = Query(default=None, description="Filter by scheduled date, inclusive."),
    scheduled_to: date | None = Query(default=None, description="Filter by scheduled date, inclusive."),
    branch_id: int | None = Query(default=None, gt=0),
    status: Literal["scheduled", "cancelled", "rescheduled"] | None = None,
    limit: int = Query(default=500, ge=1, le=1000),
    offset: int = Query(default=0, ge=0),
) -> dict[str, Any]:
    if created_from and created_to and created_from > created_to:
        raise HTTPException(status_code=422, detail="created_from must be on or before created_to.")
    if scheduled_from and scheduled_to and scheduled_from > scheduled_to:
        raise HTTPException(status_code=422, detail="scheduled_from must be on or before scheduled_to.")

    conditions = []
    parameters: dict[str, Any] = {"limit": limit, "offset": offset}
    for parameter, column, value in (
        ("created_from", "a.created_date", created_from),
        ("created_to", "a.created_date", created_to),
        ("scheduled_from", "a.scheduled_date", scheduled_from),
        ("scheduled_to", "a.scheduled_date", scheduled_to),
        ("branch_id", "a.branch_id", branch_id),
        ("status", "a.status", status),
    ):
        if value is not None:
            operator = ">=" if parameter.endswith("_from") else "<="
            if parameter in {"branch_id", "status"}:
                operator = "="
            conditions.append(f"{column} {operator} :{parameter}")
            parameters[parameter] = value

    where_clause = " AND ".join(conditions) if conditions else "1 = 1"
    select_from = """
        FROM appointments AS a
        JOIN branches AS b ON b.id = a.branch_id
    """

    with get_engine().connect() as connection:
        total = connection.execute(
            text(f"SELECT COUNT(*) {select_from} WHERE {where_clause}"),
            parameters,
        ).scalar_one()
        rows = connection.execute(
            text(
                f"""
                SELECT a.id, a.legacy_id_lg, a.branch_id, b.name AS branch_name,
                       a.scheduled_date, CAST(a.scheduled_time AS CHAR) AS scheduled_time,
                       a.status, a.plate, a.customer_name,
                        COALESCE(a.document_number, a.legacy_document_number_raw) AS document_number,
                        a.phone, a.email,
                       a.vehicle_model, a.vehicle_type,
                       a.service_level_1_snapshot, a.service_level_2_snapshot,
                       a.service_level_3_snapshot, a.comments,
                        a.call_direction, a.campaign_id, a.campaign_snapshot, a.created_date,
                       CAST(a.created_time AS CHAR) AS created_time,
                       a.created_by_user_id, a.legacy_created_by_name,
                       a.cancelled_at, a.cancellation_reason, a.cancelled_by_user_id,
                       a.rescheduled_from_appointment_id, a.updated_at, a.updated_by_user_id
                {select_from}
                WHERE {where_clause}
                ORDER BY a.created_date DESC, a.id DESC
                LIMIT :limit OFFSET :offset
                """
            ),
            parameters,
        ).mappings().all()

    items = []
    for row in rows:
        item = dict(row)
        for integer_field in (
            "id",
            "legacy_id_lg",
            "branch_id",
            "created_by_user_id",
            "cancelled_by_user_id",
            "rescheduled_from_appointment_id",
            "updated_by_user_id",
        ):
            if item[integer_field] is not None:
                item[integer_field] = int(item[integer_field])
        item["scheduled_time"] = _database_time(item["scheduled_time"])
        item["created_time"] = _database_time(item["created_time"])
        items.append(item)

    return {
        "items": items,
        "total": int(total),
        "limit": limit,
        "offset": offset,
        "has_more": offset + len(items) < int(total),
    }


def _database_time(value: str | time | None) -> time | None:
    if value is None or isinstance(value, time):
        return value
    time_text = str(value)
    hour, remainder = time_text.split(":", maxsplit=1)
    return time.fromisoformat(f"{hour.zfill(2)}:{remainder}")
