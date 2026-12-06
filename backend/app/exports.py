from datetime import date, datetime, time
from pathlib import Path
from tempfile import NamedTemporaryFile
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import FileResponse
from openpyxl import Workbook
from sqlalchemy import text
from starlette.background import BackgroundTask

from app.database import get_engine
from app.security import get_authenticated_user

router = APIRouter(prefix="/api/v1/exports", tags=["exports"])

COLUMNS = [
    ("ID de cita", "id"), ("ID histórico", "legacy_id_lg"), ("ID de sede", "branch_id"), ("Sede", "branch_name"),
    ("Fecha agendada", "scheduled_date"), ("Hora agendada", "scheduled_time"),
    ("Estado", "status"), ("Placa", "plate"), ("Cliente", "customer_name"),
    ("Documento", "document_number"), ("Teléfono", "phone"), ("Correo", "email"),
    ("Modelo", "vehicle_model"), ("Tipo de vehículo", "vehicle_type"),
    ("Servicio nivel 1", "service_level_1_snapshot"),
    ("Servicio nivel 2", "service_level_2_snapshot"),
    ("Servicio nivel 3", "service_level_3_snapshot"),
    ("Comentarios", "comments"),
    ("Origen de llamada", "call_direction"), ("Campaña", "campaign_snapshot"), ("Fecha de creación", "created_date"),
    ("Hora de creación", "created_time"), ("ID de creador", "created_by_user_id"),
    ("Creador histórico", "legacy_created_by_name"),
    ("Cancelada el", "cancelled_at"), ("Motivo de cancelación", "cancellation_reason"),
    ("ID de quien canceló", "cancelled_by_user_id"),
    ("Reprogramada desde ID", "rescheduled_from_appointment_id"),
    ("Actualizada el", "updated_at"), ("ID de quien actualizó", "updated_by_user_id"),
]


def _excel_value(value: Any) -> Any:
    if value is None:
        return ""
    if isinstance(value, (date, datetime, time)):
        return value.isoformat(sep=" ") if isinstance(value, datetime) else value.isoformat()
    if isinstance(value, str):
        # Excel interprets these prefixes as formulas even in downloaded files.
        return "'" + value if value.startswith(("=", "+", "-", "@", "\t", "\r")) else value
    return value


@router.get("/appointments")
def export_appointments(
    created_from: date | None = None,
    created_to: date | None = None,
    scheduled_from: date | None = None,
    scheduled_to: date | None = None,
    branch_id: int | None = Query(default=None, gt=0),
    status: Literal["scheduled", "cancelled", "rescheduled"] | None = None,
    user: dict[str, Any] = Depends(get_authenticated_user),
) -> FileResponse:
    if user["role"] not in {"supervisor", "superadmin"} and not user["can_export"]:
        raise HTTPException(status_code=403, detail="Export permission required.")
    if created_from and created_to and created_from > created_to:
        raise HTTPException(status_code=422, detail="created_from must be on or before created_to.")
    if scheduled_from and scheduled_to and scheduled_from > scheduled_to:
        raise HTTPException(status_code=422, detail="scheduled_from must be on or before scheduled_to.")

    conditions = []
    params: dict[str, Any] = {}
    for key, column, value in (
        ("created_from", "a.created_date", created_from),
        ("created_to", "a.created_date", created_to),
        ("scheduled_from", "a.scheduled_date", scheduled_from),
        ("scheduled_to", "a.scheduled_date", scheduled_to),
        ("branch_id", "a.branch_id", branch_id),
        ("status", "a.status", status),
    ):
        if value is None:
            continue
        operator = "=" if key in {"branch_id", "status"} else ">=" if key.endswith("_from") else "<="
        conditions.append(f"{column} {operator} :{key}")
        params[key] = value
    where_clause = " AND ".join(conditions) if conditions else "1 = 1"

    sql = text(f"""
        SELECT a.id, a.legacy_id_lg, a.branch_id, b.name AS branch_name,
               a.scheduled_date, CAST(a.scheduled_time AS CHAR) AS scheduled_time,
               a.status, a.plate, a.customer_name,
                COALESCE(a.document_number, a.legacy_document_number_raw) AS document_number,
                a.phone,
               a.email, a.vehicle_model, a.vehicle_type,
               a.service_level_1_snapshot, a.service_level_2_snapshot,
               a.service_level_3_snapshot, a.comments,
                a.call_direction, a.campaign_snapshot, a.created_date,
               CAST(a.created_time AS CHAR) AS created_time, a.created_by_user_id,
               a.legacy_created_by_name, a.cancelled_at, a.cancellation_reason,
               a.cancelled_by_user_id, a.rescheduled_from_appointment_id,
               a.updated_at, a.updated_by_user_id
        FROM appointments AS a
        JOIN branches AS b ON b.id = a.branch_id
        WHERE {where_clause}
        ORDER BY a.created_date DESC, a.id DESC
    """)

    workbook = Workbook(write_only=True)
    sheet = workbook.create_sheet("Citas")
    sheet.append([title for title, _ in COLUMNS])
    path: Path | None = None
    try:
        with get_engine().connect().execution_options(stream_results=True) as connection:
            result = connection.execute(sql, params).mappings()
            for index, row in enumerate(result, start=1):
                if index >= 1048576:
                    raise HTTPException(status_code=422, detail="Too many rows for one Excel sheet. Apply date filters.")
                sheet.append([_excel_value(row[key]) for _, key in COLUMNS])
        with NamedTemporaryFile(suffix=".xlsx", delete=False) as temp:
            path = Path(temp.name)
        workbook.save(path)
    except Exception:
        if path is not None:
            path.unlink(missing_ok=True)
        raise
    finally:
        workbook.close()

    return FileResponse(
        path,
        filename=f"citas_motos_{date.today().isoformat()}.xlsx",
        media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        background=BackgroundTask(path.unlink, missing_ok=True),
    )
