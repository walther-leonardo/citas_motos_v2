import sys
import unittest
from datetime import datetime, time
from pathlib import Path
from unittest.mock import MagicMock, patch

from fastapi import HTTPException
from pydantic import ValidationError

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from app.lunch import LunchPeriod, lunch_warnings
from app.planner import get_planner
from app.schedules import DayScheduleInput, _lunch_for_save


def lunch(space, start="12:00", end="13:00"):
    return LunchPeriod(space=space, start=start, end=end)


def schedule(periods=None, **changes):
    return DayScheduleInput(**{
        "opens_at": "07:00", "closes_at": "18:00", "lunch_periods": periods, **changes,
    })


class LunchRulesTest(unittest.TestCase):
    def test_optional_distinct_and_identical_periods(self):
        self.assertEqual(_lunch_for_save(schedule(), []), [])
        for second_start in ("12:00", "12:20"):
            periods = [lunch(1), lunch(2, second_start)]
            self.assertEqual(_lunch_for_save(schedule(periods), []), periods)
        with self.assertRaises(HTTPException):
            _lunch_for_save(schedule([lunch(1), lunch(1)]), [])

    def test_alignment_relative_to_open_and_valid_end(self):
        for start, end in [("12:00", "11:40"), ("12:00", "12:00"), ("12:00:01", "13:00")]:
            with self.assertRaises(ValidationError):
                lunch(1, start, end)
        valid = lunch(1, "12:15", "13:15")
        self.assertEqual(_lunch_for_save(schedule([valid], opens_at="07:15"), []), [valid])
        for period in [lunch(1, "12:05"), lunch(1, "06:40"), lunch(3)]:
            with self.assertRaises(HTTPException):
                _lunch_for_save(schedule([period]), [])

    def test_inherited_periods_preserved_on_schedule_changes(self):
        existing = [lunch(1, "12:20"), lunch(2)]
        changed = schedule(interval_minutes=30, capacity_per_interval=1, closes_at="12:30")
        self.assertEqual(_lunch_for_save(changed, existing), existing)
        self.assertEqual(_lunch_for_save(schedule(existing, interval_minutes=30), existing), existing)
        self.assertEqual(_lunch_for_save(schedule([]), existing), [])
        closed = DayScheduleInput(is_open=False)
        self.assertEqual(_lunch_for_save(closed, existing), existing)
        self.assertEqual(len(lunch_warnings(existing, time(7), time(12, 30), 30, 1)), 2)

    def test_strict_overlap_and_multiple_intervals(self):
        period = lunch(1, "12:20", "13:00")
        self.assertEqual([period.overlaps(time(h, m), time(eh, em)) for h, m, eh, em in [
            (12, 0, 12, 20), (12, 20, 12, 40), (12, 40, 13, 0), (13, 0, 13, 20)
        ]], [False, True, True, False])


class FixedDateTime(datetime):
    today = datetime(2027, 1, 4, 8)  # Monday in Lima.

    @classmethod
    def now(cls, tz=None):
        return cls.today.replace(tzinfo=tz)


class PlannerLunchTest(unittest.TestCase):
    def planner(self, today: datetime, branch_id: int):
        FixedDateTime.today = today
        engine = MagicMock()
        conn = engine.connect.return_value.__enter__.return_value
        monday = datetime(2027, 1, 4).date()
        wednesday = datetime(2027, 1, 6).date()
        periods = [lunch(1, "12:20").model_dump(mode="json"), lunch(2).model_dump(mode="json")] if branch_id == 1 else []

        def execute(statement, params):
            sql = str(statement)
            self.assertEqual(params["branch_id"], branch_id)
            result = MagicMock()
            if "FROM branches" in sql:
                result.mappings.return_value.first.return_value = {"name": f"Sede {branch_id}"}
            elif "FROM branch_schedule_versions" in sql:
                result.mappings.return_value.all.return_value = [
                    {"id": version, "valid_from": start, "valid_to": end, "weekday": weekday,
                     "is_open": weekday <= 6, "opens_at": "07:00", "closes_at": "18:00",
                     "capacity_per_interval": 2, "interval_minutes": interval,
                     "lunch_periods": periods if weekday <= 5 else [lunch(2, "11:00", "12:00").model_dump(mode="json")]}
                    for version, start, end, interval in (
                        (2, wednesday, None, 30), (1, monday, datetime(2027, 1, 5).date(), 20)
                    ) for weekday in range(1, 8)
                ]
            elif "FROM appointments" in sql and branch_id == 1 and today.date() == monday:
                result.mappings.return_value.all.return_value = [
                    dict(id=i, branch_id=1, scheduled_date=monday, scheduled_time="12:20:00",
                         status="scheduled", plate="TEST", customer_name="Fixture", phone="",
                         **dict.fromkeys(("document_number", "email", "vehicle_model", "vehicle_type",
                             "comments", "call_direction", "campaign_id", "campaign_snapshot",
                             "service_level_1_snapshot", "service_level_2_snapshot", "service_level_3_snapshot")))
                    for i in (1, 2, 3)
                ]
            else:
                result.mappings.return_value.all.return_value = []
            return result

        conn.execute.side_effect = execute
        with patch("app.planner.get_engine", return_value=engine), patch("app.planner.datetime", FixedDateTime):
            return get_planner(branch_id)

    def test_future_marking_today_warning_saturday_and_capacity(self):
        data = self.planner(datetime(2027, 1, 4, 8), 1)
        self.assertEqual(data.lunch_warnings, [])
        at = lambda day, start: next(slot for slot in day.slots if slot.start_time == start)
        overlap = at(data.days[2], time(12))
        self.assertEqual([period.space for period in overlap.lunch_periods], [1, 2])
        self.assertTrue(overlap.bookable)
        self.assertEqual(overlap.available_spaces, 2)
        self.assertEqual(at(data.days[2], time(13)).lunch_periods, [])
        overflow = at(data.days[0], time(12, 20))
        self.assertEqual(len(overflow.appointments), 3)
        self.assertEqual(len(overflow.lunch_periods), 2)
        self.assertFalse(overflow.bookable)
        self.assertEqual([period.space for period in at(data.days[5], time(11)).lunch_periods], [2])
        self.assertIn("límites", self.planner(datetime(2027, 1, 6, 8), 1).lunch_warnings[0])
        other = self.planner(datetime(2027, 1, 4, 8), 2)
        self.assertEqual(len(other.lunch_warnings), 1)
        self.assertFalse(at(other.days[0], time(12)).lunch_periods)
