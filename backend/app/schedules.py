import json
from datetime import date, datetime, time, timedelta
from typing import Any, Literal
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field, model_validator
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.database import get_engine
from app.security import require_roles
from app.lunch import LunchPeriod, lunch_problem, read_lunch


router = APIRouter(
    prefix="/api/v1/admin/branches",
    tags=["schedule administration"],
    dependencies=[Depends(require_roles("supervisor", "superadmin"))],
)
LIMA_TIMEZONE = ZoneInfo("America/Lima")


class DayScheduleInput(BaseModel):
    is_open: bool = True
    opens_at: time | None = None
    closes_at: time | None = None
    interval_minutes: Literal[15, 20, 30] = 20
    capacity_per_interval: int = Field(default=2, ge=1, le=65535)

    lunch_periods: list[LunchPeriod] | None = None

    @model_validator(mode="after")
    def validate_time_range(self):
        if self.is_open:
            if self.opens_at is None or self.closes_at is None:
                raise ValueError("Opening and closing times are required for an open day.")
            if any(
                value.second or value.microsecond or value.tzinfo is not None
                for value in (self.opens_at, self.closes_at)
            ):
                raise ValueError("Use local opening and closing times with minute precision.")
            if self.closes_at <= self.opens_at:
                raise ValueError("Closing time must be later than opening time.")
        elif self.opens_at is not None or self.closes_at is not None:
            raise ValueError("Closed days must not have opening or closing times.")
        return self


class ScheduleSetRequest(BaseModel):
    valid_from: date
    weekdays: DayScheduleInput
    saturday: DayScheduleInput

    @model_validator(mode="after")
    def validate_weekdays(self):
        if not self.weekdays.is_open:
            raise ValueError("Monday through Friday must be configured as open.")
        return self


class ScheduleDayResponse(BaseModel):
    weekday: int
    is_open: bool
    opens_at: time | None
    closes_at: time | None
    interval_minutes: int
    capacity_per_interval: int
    lunch_periods: list[LunchPeriod] = Field(default_factory=list)


class ScheduleVersionResponse(BaseModel):
    id: int
    branch_id: int
    valid_from: date
    valid_to: date | None
    created_at: datetime
    days: list[ScheduleDayResponse]


class ClosureInput(BaseModel):
    closure_date: date
    reason: str | None = Field(default=None, max_length=240)

    @model_validator(mode="after")
    def clean_reason(self):
        if self.reason is not None:
            self.reason = self.reason.strip() or None
        return self


class ClosureResponse(BaseModel):
    id: int
    branch_id: int
    closure_date: date
    reason: str | None


def _time_value(value: str | time | None) -> time | None:
    if value is None or isinstance(value, time):
        return value
    return time.fromisoformat(str(value))


def _day_values(weekday: int, config: DayScheduleInput) -> dict[str, Any]:
    return {
        "weekday": weekday,
        "is_open": config.is_open,
        "opens_at": config.opens_at if config.is_open else None,
        "closes_at": config.closes_at if config.is_open else None,
        "interval_minutes": config.interval_minutes,
        "capacity_per_interval": config.capacity_per_interval,
    }


@router.get("/{branch_id}/schedules", response_model=list[ScheduleVersionResponse])
def list_schedules(branch_id: int) -> list[dict[str, Any]]:
    with get_engine().connect() as connection:
        branch = connection.execute(
            text("SELECT id FROM branches WHERE id = :branch_id"),
            {"branch_id": branch_id},
        ).first()
        if branch is None:
            raise HTTPException(status_code=404, detail="Branch not found.")

        rows = connection.execute(
            text(
                """
                SELECT v.id AS version_id, v.branch_id, v.valid_from, v.valid_to,
                       v.created_at, d.weekday, d.is_open,
                       CAST(d.opens_at AS CHAR) AS opens_at,
                       CAST(d.closes_at AS CHAR) AS closes_at,
                       d.interval_minutes, d.capacity_per_interval, d.lunch_periods
                FROM branch_schedule_versions AS v
                LEFT JOIN branch_schedule_days AS d
                  ON d.schedule_version_id = v.id
                WHERE v.branch_id = :branch_id
                ORDER BY v.valid_from DESC, d.weekday
                """
            ),
            {"branch_id": branch_id},
        ).mappings().all()

    versions: dict[int, dict[str, Any]] = {}
    for row in rows:
        version_id = int(row["version_id"])
        version = versions.setdefault(
            version_id,
            {
                "id": version_id,
                "branch_id": int(row["branch_id"]),
                "valid_from": row["valid_from"],
                "valid_to": row["valid_to"],
                "created_at": row["created_at"],
                "days": [],
            },
        )
        if row["weekday"] is not None:
            version["days"].append(
                {
                    "weekday": int(row["weekday"]),
                    "is_open": bool(row["is_open"]),
                    "opens_at": _time_value(row["opens_at"]),
                    "closes_at": _time_value(row["closes_at"]),
                    "interval_minutes": int(row["interval_minutes"]),
                    "capacity_per_interval": int(row["capacity_per_interval"]),
                    "lunch_periods": read_lunch(row["lunch_periods"]),
                }
            )

    return list(versions.values())


def _lunch_for_save(config: DayScheduleInput, previous: list[LunchPeriod]) -> list[LunchPeriod]:
    if config.lunch_periods is None:
        return previous
    old_by_space = {period.space: period for period in previous}
    seen = set()
    for period in config.lunch_periods:
        if period.space in seen:
            raise HTTPException(422, f"Almuerzo duplicado en el espacio {period.space}.")
        seen.add(period.space)
        if old_by_space.get(period.space) == period:
            continue
        if not config.is_open:
            raise HTTPException(422, "Configura almuerzos nuevos solo para días abiertos.")
        assert config.opens_at is not None and config.closes_at is not None
        problem = lunch_problem(period, config.opens_at, config.closes_at,
                                config.interval_minutes, config.capacity_per_interval)
        if problem:
            raise HTTPException(422, f"Espacio {period.space}: el almuerzo {problem}.")
    return sorted(config.lunch_periods, key=lambda period: period.space)


@router.put("/{branch_id}/schedule", response_model=ScheduleVersionResponse)
def save_schedule(
    branch_id: int,
    payload: ScheduleSetRequest,
    actor: dict[str, Any] = Depends(require_roles("supervisor", "superadmin")),
) -> dict[str, Any]:
    today = datetime.now(LIMA_TIMEZONE).date()
    if payload.valid_from < today:
        raise HTTPException(
            status_code=422,
            detail="Schedule validity cannot start in the past.",
        )

    weekday_configs = [_day_values(day, payload.weekdays) for day in range(1, 6)]
    weekday_configs.append(_day_values(6, payload.saturday))
    weekday_configs.append(
        {
            "weekday": 7,
            "is_open": False,
            "opens_at": None,
            "closes_at": None,
            "interval_minutes": 20,
            "capacity_per_interval": 2,
        }
    )

    with get_engine().begin() as connection:
        branch = connection.execute(
            text("SELECT id FROM branches WHERE id = :branch_id FOR UPDATE"),
            {"branch_id": branch_id},
        ).first()
        if branch is None:
            raise HTTPException(status_code=404, detail="Branch not found.")

        lunch_rows = connection.execute(text("""
            SELECT d.weekday, d.lunch_periods
            FROM branch_schedule_days d
            WHERE d.schedule_version_id = (
                SELECT id FROM branch_schedule_versions
                WHERE branch_id = :branch_id AND valid_from <= :day
                  AND (valid_from = :day OR valid_to IS NULL OR valid_to >= :day)
                ORDER BY valid_from DESC LIMIT 1
            ) AND d.weekday IN (1, 6)
        """), {"branch_id": branch_id, "day": payload.valid_from}).mappings()
        previous_lunch = {row["weekday"]: read_lunch(row["lunch_periods"]) for row in lunch_rows}
        weekdays = _lunch_for_save(payload.weekdays, previous_lunch.get(1, []))
        saturday = _lunch_for_save(payload.saturday, previous_lunch.get(6, []))
        for config in weekday_configs:
            periods = weekdays if config["weekday"] <= 5 else saturday if config["weekday"] == 6 else []
            config["lunch_periods"] = json.dumps([period.model_dump(mode="json") for period in periods]) if periods else None

        next_version = connection.execute(
            text(
                """
                SELECT id, valid_from
                FROM branch_schedule_versions
                WHERE branch_id = :branch_id
                  AND valid_from > :valid_from
                ORDER BY valid_from
                LIMIT 1
                """
            ),
            {"branch_id": branch_id, "valid_from": payload.valid_from},
        ).mappings().first()
        valid_to = (
            next_version["valid_from"] - timedelta(days=1)
            if next_version is not None
            else None
        )

        existing = connection.execute(
            text(
                """
                SELECT id
                FROM branch_schedule_versions
                WHERE branch_id = :branch_id AND valid_from = :valid_from
                """
            ),
            {"branch_id": branch_id, "valid_from": payload.valid_from},
        ).mappings().first()

        if existing is not None:
            version_id = int(existing["id"])
            connection.execute(
                text(
                    """
                    UPDATE branch_schedule_versions
                    SET valid_to = :valid_to,
                        created_by_user_id = :user_id,
                        created_at = CURRENT_TIMESTAMP(6)
                    WHERE id = :version_id
                    """
                ),
                {
                    "valid_to": valid_to,
                    "user_id": actor["id"],
                    "version_id": version_id,
                },
            )
            connection.execute(
                text("DELETE FROM branch_schedule_days WHERE schedule_version_id = :version_id"),
                {"version_id": version_id},
            )
        else:
            previous_version = connection.execute(
                text(
                    """
                    SELECT id
                    FROM branch_schedule_versions
                    WHERE branch_id = :branch_id
                      AND valid_from < :valid_from
                      AND (valid_to IS NULL OR valid_to >= :valid_from)
                    ORDER BY valid_from DESC
                    LIMIT 1
                    """
                ),
                {"branch_id": branch_id, "valid_from": payload.valid_from},
            ).mappings().first()

            if previous_version is not None:
                connection.execute(
                    text(
                        """
                        UPDATE branch_schedule_versions
                        SET valid_to = :valid_to
                        WHERE id = :version_id
                        """
                    ),
                    {
                        "valid_to": payload.valid_from - timedelta(days=1),
                        "version_id": previous_version["id"],
                    },
                )

            result = connection.execute(
                text(
                    """
                    INSERT INTO branch_schedule_versions (
                        branch_id, valid_from, valid_to, created_by_user_id
                    )
                    VALUES (:branch_id, :valid_from, :valid_to, :user_id)
                    """
                ),
                {
                    "branch_id": branch_id,
                    "valid_from": payload.valid_from,
                    "valid_to": valid_to,
                    "user_id": actor["id"],
                },
            )
            version_id = int(result.lastrowid)

        connection.execute(
            text(
                """
                INSERT INTO branch_schedule_days (
                    schedule_version_id, weekday, is_open, opens_at, closes_at,
                    interval_minutes, capacity_per_interval, lunch_periods
                )
                VALUES (
                    :version_id, :weekday, :is_open, :opens_at, :closes_at,
                    :interval_minutes, :capacity_per_interval, :lunch_periods
                )
                """
            ),
            [
                {
                    **config,
                    "version_id": version_id,
                }
                for config in weekday_configs
            ],
        )

        version_row = connection.execute(
            text(
                """
                SELECT id, branch_id, valid_from, valid_to, created_at
                FROM branch_schedule_versions
                WHERE id = :version_id
                """
            ),
            {"version_id": version_id},
        ).mappings().one()

        day_rows = connection.execute(
            text(
                """
                SELECT weekday, is_open,
                       CAST(opens_at AS CHAR) AS opens_at,
                       CAST(closes_at AS CHAR) AS closes_at,
                       interval_minutes, capacity_per_interval, lunch_periods
                FROM branch_schedule_days
                WHERE schedule_version_id = :version_id
                ORDER BY weekday
                """
            ),
            {"version_id": version_id},
        ).mappings().all()

    return {
        "id": int(version_row["id"]),
        "branch_id": int(version_row["branch_id"]),
        "valid_from": version_row["valid_from"],
        "valid_to": version_row["valid_to"],
        "created_at": version_row["created_at"],
        "days": [
            {
                "weekday": int(row["weekday"]),
                "is_open": bool(row["is_open"]),
                "opens_at": _time_value(row["opens_at"]),
                "closes_at": _time_value(row["closes_at"]),
                "interval_minutes": int(row["interval_minutes"]),
                "capacity_per_interval": int(row["capacity_per_interval"]),
                "lunch_periods": read_lunch(row["lunch_periods"]),
            }
            for row in day_rows
        ],
    }


@router.get("/{branch_id}/closures", response_model=list[ClosureResponse])
def list_closures(
    branch_id: int,
    from_date: date | None = None,
    to_date: date | None = None,
) -> list[dict[str, Any]]:
    today = datetime.now(LIMA_TIMEZONE).date()
    start_date = from_date or today
    end_date = to_date or today + timedelta(days=90)
    if end_date < start_date:
        raise HTTPException(status_code=422, detail="to_date must be on or after from_date.")

    with get_engine().connect() as connection:
        branch = connection.execute(
            text("SELECT id FROM branches WHERE id = :branch_id"),
            {"branch_id": branch_id},
        ).first()
        if branch is None:
            raise HTTPException(status_code=404, detail="Branch not found.")

        rows = connection.execute(
            text(
                """
                SELECT id, branch_id, closure_date, reason
                FROM branch_date_closures
                WHERE branch_id = :branch_id
                  AND closure_date BETWEEN :from_date AND :to_date
                ORDER BY closure_date
                """
            ),
            {
                "branch_id": branch_id,
                "from_date": start_date,
                "to_date": end_date,
            },
        ).mappings().all()
    return [dict(row) for row in rows]


@router.post("/{branch_id}/closures", response_model=ClosureResponse, status_code=201)
def create_closure(
    branch_id: int,
    payload: ClosureInput,
    actor: dict[str, Any] = Depends(require_roles("supervisor", "superadmin")),
) -> dict[str, Any]:
    today = datetime.now(LIMA_TIMEZONE).date()
    if payload.closure_date < today:
        raise HTTPException(
            status_code=422,
            detail="A closure cannot be added for a past date.",
        )

    try:
        with get_engine().begin() as connection:
            branch = connection.execute(
                text("SELECT id FROM branches WHERE id = :branch_id AND is_active = TRUE"),
                {"branch_id": branch_id},
            ).first()
            if branch is None:
                raise HTTPException(status_code=404, detail="Active branch not found.")

            result = connection.execute(
                text(
                    """
                    INSERT INTO branch_date_closures (
                        branch_id, closure_date, reason, created_by_user_id
                    )
                    VALUES (:branch_id, :closure_date, :reason, :user_id)
                    """
                ),
                {
                    "branch_id": branch_id,
                    "closure_date": payload.closure_date,
                    "reason": payload.reason,
                    "user_id": actor["id"],
                },
            )
            closure_id = int(result.lastrowid)
    except IntegrityError as exc:
        raise HTTPException(
            status_code=409,
            detail="A closure already exists for this branch and date.",
        ) from exc

    return {
        "id": closure_id,
        "branch_id": branch_id,
        "closure_date": payload.closure_date,
        "reason": payload.reason,
    }


@router.delete("/{branch_id}/closures/{closure_id}", status_code=204)
def delete_closure(
    branch_id: int,
    closure_id: int,
    _: dict[str, Any] = Depends(require_roles("supervisor", "superadmin")),
) -> None:
    with get_engine().begin() as connection:
        result = connection.execute(
            text(
                """
                DELETE FROM branch_date_closures
                WHERE id = :closure_id AND branch_id = :branch_id
                """
            ),
            {"closure_id": closure_id, "branch_id": branch_id},
        )
        if result.rowcount == 0:
            raise HTTPException(status_code=404, detail="Closure not found.")
