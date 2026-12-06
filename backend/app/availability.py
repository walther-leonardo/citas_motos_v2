from datetime import date, datetime, time, timedelta
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from sqlalchemy import text

from app.database import get_engine
from app.security import get_authenticated_user


router = APIRouter(
    prefix="/api/v1",
    tags=["availability"],
    dependencies=[Depends(get_authenticated_user)],
)
LIMA_TIMEZONE = ZoneInfo("America/Lima")
BOOKED_STATUS = "scheduled"


class AvailableSlot(BaseModel):
    start_time: time
    capacity: int
    booked: int
    held: int
    available_spaces: int
    available: bool


class AvailabilityResponse(BaseModel):
    branch_id: int
    date: date
    is_open: bool
    reason: str | None = None
    interval_minutes: int | None = None
    capacity_per_interval: int | None = None
    slots: list[AvailableSlot]


def _database_time(value: str | time | timedelta | None) -> time | None:
    if value is None:
        return None
    if isinstance(value, time):
        return value
    if isinstance(value, timedelta):
        seconds = int(value.total_seconds()) % (24 * 60 * 60)
        return time(
            hour=seconds // 3600,
            minute=(seconds % 3600) // 60,
            second=seconds % 60,
        )
    return time.fromisoformat(str(value))


@router.get("/availability", response_model=AvailabilityResponse)
def get_availability(
    branch_id: int = Query(gt=0),
    requested_date: date = Query(alias="date"),
) -> AvailabilityResponse:
    now_lima = datetime.now(LIMA_TIMEZONE)
    today = now_lima.date()
    if requested_date < today or requested_date > today + timedelta(days=14):
        raise HTTPException(
            status_code=422,
            detail="Date must be today or within the next 14 days.",
        )

    with get_engine().connect() as connection:
        branch = connection.execute(
            text("SELECT is_active FROM branches WHERE id = :branch_id"),
            {"branch_id": branch_id},
        ).mappings().first()

        if branch is None or not branch["is_active"]:
            raise HTTPException(status_code=404, detail="Active branch not found.")

        closure = connection.execute(
            text(
                """
                SELECT reason
                FROM branch_date_closures
                WHERE branch_id = :branch_id
                  AND closure_date = :requested_date
                """
            ),
            {"branch_id": branch_id, "requested_date": requested_date},
        ).mappings().first()

        if closure is not None:
            return AvailabilityResponse(
                branch_id=branch_id,
                date=requested_date,
                is_open=False,
                reason=closure["reason"] or "Branch closed for this date.",
                slots=[],
            )

        schedule_version = connection.execute(
            text(
                """
                SELECT id
                FROM branch_schedule_versions
                WHERE branch_id = :branch_id
                  AND valid_from <= :requested_date
                  AND (valid_to IS NULL OR valid_to >= :requested_date)
                ORDER BY valid_from DESC
                LIMIT 1
                """
            ),
            {"branch_id": branch_id, "requested_date": requested_date},
        ).mappings().first()

        if schedule_version is None:
            raise HTTPException(
                status_code=409,
                detail="No schedule is configured for this branch and date.",
            )

        schedule_day = connection.execute(
            text(
                """
                SELECT is_open, CAST(opens_at AS CHAR) AS opens_at,
                       CAST(closes_at AS CHAR) AS closes_at,
                       interval_minutes, capacity_per_interval
                FROM branch_schedule_days
                WHERE schedule_version_id = :schedule_version_id
                  AND weekday = :weekday
                """
            ),
            {
                "schedule_version_id": schedule_version["id"],
                "weekday": requested_date.isoweekday(),
            },
        ).mappings().first()

        if schedule_day is None:
            raise HTTPException(
                status_code=409,
                detail="The branch schedule is missing this weekday.",
            )

        if not schedule_day["is_open"]:
            return AvailabilityResponse(
                branch_id=branch_id,
                date=requested_date,
                is_open=False,
                reason="Branch is closed on this weekday.",
                slots=[],
            )

        opens_at = _database_time(schedule_day["opens_at"])
        closes_at = _database_time(schedule_day["closes_at"])
        interval_minutes = int(schedule_day["interval_minutes"])
        capacity = int(schedule_day["capacity_per_interval"])

        if (
            opens_at is None
            or closes_at is None
            or closes_at <= opens_at
            or interval_minutes not in {15, 20, 30}
            or capacity < 1
        ):
            raise HTTPException(
                status_code=409,
                detail="The branch schedule configuration is invalid.",
            )

        bookings = connection.execute(
            text(
                """
                SELECT CAST(scheduled_time AS CHAR) AS scheduled_time,
                       COUNT(*) AS total
                FROM appointments
                WHERE branch_id = :branch_id
                  AND scheduled_date = :requested_date
                  AND status = :booked_status
                GROUP BY scheduled_time
                """
            ),
            {
                "branch_id": branch_id,
                "requested_date": requested_date,
                "booked_status": BOOKED_STATUS,
            },
        ).mappings().all()

        holds = connection.execute(
            text(
                """
                SELECT CAST(scheduled_time AS CHAR) AS scheduled_time,
                       COUNT(*) AS total
                FROM slot_holds
                WHERE branch_id = :branch_id
                  AND scheduled_date = :requested_date
                  AND expires_at > CURRENT_TIMESTAMP(6)
                GROUP BY scheduled_time
                """
            ),
            {"branch_id": branch_id, "requested_date": requested_date},
        ).mappings().all()

    booked_by_time = {
        _database_time(row["scheduled_time"]): int(row["total"])
        for row in bookings
    }
    held_by_time = {
        _database_time(row["scheduled_time"]): int(row["total"])
        for row in holds
    }

    interval = timedelta(minutes=interval_minutes)
    slot_start = datetime.combine(requested_date, opens_at)
    closing_time = datetime.combine(requested_date, closes_at)
    slots: list[AvailableSlot] = []

    while slot_start + interval <= closing_time:
        if requested_date == today and slot_start <= now_lima.replace(tzinfo=None):
            slot_start += interval
            continue

        slot_end = slot_start + interval
        booked = sum(
            count
            for booked_time, count in booked_by_time.items()
            if booked_time is not None
            and slot_start.time() <= booked_time < slot_end.time()
        )
        held = sum(
            count
            for held_time, count in held_by_time.items()
            if held_time is not None
            and slot_start.time() <= held_time < slot_end.time()
        )
        available_spaces = max(0, capacity - booked - held)
        slots.append(
            AvailableSlot(
                start_time=slot_start.time(),
                capacity=capacity,
                booked=booked,
                held=held,
                available_spaces=available_spaces,
                available=available_spaces > 0,
            )
        )
        slot_start = slot_end

    return AvailabilityResponse(
        branch_id=branch_id,
        date=requested_date,
        is_open=True,
        interval_minutes=interval_minutes,
        capacity_per_interval=capacity,
        slots=slots,
    )
