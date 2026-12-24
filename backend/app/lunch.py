"""Informational lunch periods on numbered schedule spaces."""
import json
from datetime import time

from pydantic import BaseModel, Field, model_validator


class LunchPeriod(BaseModel):
    space: int = Field(ge=1, le=65535)
    start: time
    end: time

    @model_validator(mode="after")
    def validate_period(self):
        if any(t.second or t.microsecond or t.tzinfo is not None for t in (self.start, self.end)):
            raise ValueError("Usa horas locales con precisión de minutos.")
        if self.end <= self.start:
            raise ValueError("El fin del almuerzo debe ser posterior al inicio.")
        return self

    def overlaps(self, start: time, end: time) -> bool:
        return start < self.end and end > self.start


def read_lunch(raw) -> list[LunchPeriod]:
    if isinstance(raw, (str, bytes)):
        raw = json.loads(raw)
    return [LunchPeriod.model_validate(period) for period in (raw or [])]


def lunch_problem(period: LunchPeriod, opens: time, closes: time,
                  interval: int, capacity: int) -> str | None:
    if period.space > capacity:
        return "supera los cupos configurados"
    if not opens <= period.start < period.end <= closes:
        return "queda fuera del horario"
    opening = opens.hour * 60 + opens.minute
    if any((t.hour * 60 + t.minute - opening) % interval for t in (period.start, period.end)):
        return "no coincide con los límites de los tramos"
    return None


def lunch_warnings(periods: list[LunchPeriod], opens: time, closes: time,
                   interval: int, capacity: int) -> list[str]:
    if not periods:
        return ["Falta configurar el almuerzo de la sede para hoy."]
    configured = {period.space for period in periods}
    missing = [number for number in range(1, capacity + 1) if number not in configured]
    issues = []
    if missing:
        spaces = ", ".join(map(str, missing[:8]))
        extra = f" y {len(missing) - 8} más" if len(missing) > 8 else ""
        issues.append(f"Sin almuerzo en espacios {spaces}{extra}.")
    by_issue: dict[str, list[int]] = {}
    for period in periods:
        problem = lunch_problem(period, opens, closes, interval, capacity)
        if problem:
            by_issue.setdefault(problem, []).append(period.space)
    for problem, numbers in by_issue.items():
        spaces = ", ".join(map(str, numbers[:8]))
        extra = f" y {len(numbers) - 8} más" if len(numbers) > 8 else ""
        issues.append(f"Revisar espacios {spaces}{extra}: el almuerzo {problem}.")
    return issues
