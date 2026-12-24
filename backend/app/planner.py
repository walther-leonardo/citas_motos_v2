from collections import defaultdict
from datetime import date, datetime, time, timedelta
from typing import Any
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import text

from app.database import get_engine
from app.security import get_authenticated_user
from app.lunch import LunchPeriod, lunch_warnings, read_lunch


router = APIRouter(
    prefix="/api/v1",
    tags=["planner"],
    dependencies=[Depends(get_authenticated_user)],
)
LIMA = ZoneInfo("America/Lima")


class PlannerAppointment(BaseModel):
    id: int
    branch_id: int
    scheduled_date: date
    scheduled_time: time
    status: str
    plate: str
    customer_name: str
    phone: str
    document_number: str | None
    email: str | None
    vehicle_model: str | None
    vehicle_type: str | None
    comments: str | None
    call_direction: str | None
    campaign_id: int | None
    campaign_snapshot: str | None
    service_level_1_snapshot: str | None
    service_level_2_snapshot: str | None
    service_level_3_snapshot: str | None


class PlannerSlot(BaseModel):
    start_time: time
    capacity: int
    held: int
    available_spaces: int
    bookable: bool
    appointments: list[PlannerAppointment]
    lunch_periods: list[LunchPeriod] = Field(default_factory=list)


class PlannerDay(BaseModel):
    date: date
    reason: str | None
    total: int
    slots: list[PlannerSlot]


class PlannerResponse(BaseModel):
    branch_id: int
    branch_name: str
    days: list[PlannerDay]
    lunch_warnings: list[str] = Field(default_factory=list)


def _as_time(value: Any) -> time:
    if isinstance(value, time):
        return value
    if isinstance(value, timedelta):
        seconds = int(value.total_seconds())
        return time(seconds // 3600, seconds % 3600 // 60, seconds % 60)
    hour, rest = str(value).split(":", 1)
    return time.fromisoformat(f"{hour.zfill(2)}:{rest}")


@router.get("/planner", response_model=PlannerResponse)
def get_planner(branch_id: int = Query(gt=0)) -> PlannerResponse:
    now = datetime.now(LIMA).replace(tzinfo=None)
    first = now.date()
    last = first + timedelta(days=14)
    params = {"branch_id": branch_id, "first": first, "last": last}
    # Fetch the whole window with one connection and bounded queries.
    with get_engine().connect() as connection:
        branch = connection.execute(
            text("SELECT name FROM branches WHERE id=:branch_id AND is_active=TRUE"),
            params,
        ).mappings().first()
        if branch is None:
            raise HTTPException(status_code=404, detail="Active branch not found.")
        schedules = connection.execute(
            text("""
                SELECT v.id, v.valid_from, v.valid_to, d.weekday, d.is_open,
                       CAST(d.opens_at AS CHAR) AS opens_at,
                       CAST(d.closes_at AS CHAR) AS closes_at,
                       d.interval_minutes, d.capacity_per_interval, d.lunch_periods
                FROM branch_schedule_versions v
                JOIN branch_schedule_days d ON d.schedule_version_id=v.id
                WHERE v.branch_id=:branch_id AND v.valid_from<=:last
                  AND (v.valid_to IS NULL OR v.valid_to>=:first)
                ORDER BY v.valid_from DESC, v.id DESC
            """), params,
        ).mappings().all()
        closures = connection.execute(
            text("""
                SELECT closure_date, reason FROM branch_date_closures
                WHERE branch_id=:branch_id AND closure_date BETWEEN :first AND :last
            """), params,
        ).mappings().all()
        rows = connection.execute(
            text("""
                SELECT id, branch_id, scheduled_date,
                       CAST(scheduled_time AS CHAR) AS scheduled_time, status,
                       plate, customer_name, phone,
                       COALESCE(document_number, legacy_document_number_raw) AS document_number,
                       email,
                       vehicle_model, vehicle_type, comments,
                        call_direction, campaign_id, campaign_snapshot,
                       service_level_1_snapshot, service_level_2_snapshot,
                       service_level_3_snapshot
                FROM appointments
                WHERE branch_id=:branch_id AND scheduled_date BETWEEN :first AND :last
                  AND status='scheduled' AND scheduled_time IS NOT NULL
                ORDER BY scheduled_date, scheduled_time, id
            """), params,
        ).mappings().all()
        holds = connection.execute(
            text("""
                SELECT scheduled_date, CAST(scheduled_time AS CHAR) AS scheduled_time,
                       COUNT(*) AS total FROM slot_holds
                WHERE branch_id=:branch_id AND scheduled_date BETWEEN :first AND :last
                  AND expires_at>CURRENT_TIMESTAMP(6)
                GROUP BY scheduled_date, scheduled_time
            """), params,
        ).mappings().all()

    appointments: dict[date, list[PlannerAppointment]] = defaultdict(list)
    for row in rows:
        values = dict(row)
        values["scheduled_time"] = _as_time(values["scheduled_time"])
        item = PlannerAppointment(**values)
        appointments[item.scheduled_date].append(item)
    held: dict[date, list[tuple[time, int]]] = defaultdict(list)
    for row in holds:
        held[row["scheduled_date"]].append(
            (_as_time(row["scheduled_time"]), int(row["total"]))
        )
    closed = {row["closure_date"]: row["reason"] for row in closures}
    days = []
    warnings = []
    for offset in range(15):
        day = first + timedelta(days=offset)
        existing = appointments[day]
        eligible = [
            s for s in schedules
            if s["valid_from"] <= day
            and (s["valid_to"] is None or s["valid_to"] >= day)
        ]
        version_id = eligible[0]["id"] if eligible else None
        schedule = next((
            s for s in eligible
            if s["id"] == version_id and int(s["weekday"]) == day.isoweekday()
        ), None)
        reason = None
        if day in closed:
            reason = closed[day] or "Sede cerrada en esta fecha."
        elif schedule is None:
            reason = "Sin horario configurado."
        elif not schedule["is_open"]:
            reason = "Sede cerrada."
        slots: dict[time, PlannerSlot] = {}
        interval_bounds: dict[time, time] = {}
        if reason is None and schedule is not None:
            opens = _as_time(schedule["opens_at"])
            closes = _as_time(schedule["closes_at"])
            minutes = int(schedule["interval_minutes"])
            capacity = int(schedule["capacity_per_interval"])
            if minutes not in (15, 20, 30) or capacity < 1 or closes <= opens:
                reason = "Configuración de horario inválida."
            else:
                start = datetime.combine(day, opens)
                end = datetime.combine(day, closes)
                interval = timedelta(minutes=minutes)
                periods = read_lunch(schedule["lunch_periods"])
                if day == first:
                    warnings = lunch_warnings(periods, opens, closes, minutes, capacity)
                while start + interval <= end:
                    next_time = (start + interval).time()
                    booked = sum(
                        start.time() <= a.scheduled_time < next_time for a in existing
                    )
                    reserved = sum(
                        count for at, count in held[day]
                        if start.time() <= at < next_time
                    )
                    free = max(0, capacity - booked - reserved)
                    interval_bounds[start.time()] = next_time
                    slots[start.time()] = PlannerSlot(
                        start_time=start.time(), capacity=capacity, held=reserved,
                        available_spaces=free, bookable=start > now and free > 0,
                        appointments=[],
                        lunch_periods=[period for period in periods
                                       if period.space <= capacity and period.overlaps(start.time(), next_time)],
                    )
                    start += interval
        # Mostrar citas antiguas en el tramo actual sin alterar su hora real.
        # Las que están fuera del horario actual conservan su propia fila.
        for item in existing:
            target = next((
                start_time for start_time, end_time in interval_bounds.items()
                if start_time <= item.scheduled_time < end_time
            ), item.scheduled_time)
            if target not in slots:
                slots[target] = PlannerSlot(
                    start_time=target, capacity=0, held=0,
                    available_spaces=0, bookable=False, appointments=[],
                )
            slots[target].appointments.append(item)
        days.append(PlannerDay(
            date=day, reason=reason, total=len(existing),
            slots=[slots[key] for key in sorted(slots)],
        ))
    return PlannerResponse(branch_id=branch_id, branch_name=branch["name"], days=days, lunch_warnings=warnings)
