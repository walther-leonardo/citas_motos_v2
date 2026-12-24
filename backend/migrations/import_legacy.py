"""Prepara y, con confirmación explícita, importa logcitas sin borrar citas v2."""

import argparse
from collections import Counter
import csv
from datetime import datetime, time
import hashlib
import json
from pathlib import Path
import sys
import unicodedata


BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))
BRANCHES = {"panama": "PAN", "san miguel": "SM", "sm mml": "SM_MML", "surquillo": "SUR"}
DATE_FORMATS = ("%Y-%m-%d", "%d-%m-%Y", "%d/%m/%Y")
EMPTY = {"", "vacio", ".", "..", "-", "null", "n/a", "s/d"}
COLUMNS = (
    "id", "legacy_id_lg", "branch_id", "scheduled_date", "scheduled_time",
    "status", "plate", "customer_name", "document_number",
    "legacy_document_number_raw", "phone", "email", "vehicle_model",
    "legacy_nveh", "service_level_1_snapshot", "service_level_2_snapshot",
    "service_level_3_snapshot", "comments", "created_date", "created_time",
    "legacy_created_by_name", "legacy_scheduled_date_text",
    "legacy_scheduled_time_text", "legacy_created_date_text", "legacy_branch_name",
)


def clean(value):
    return (value or "").strip()


def optional(value):
    result = clean(value)
    return None if result.casefold() in EMPTY else result


def day(value):
    for pattern in DATE_FORMATS:
        try:
            return datetime.strptime(clean(value), pattern).date()
        except ValueError:
            pass
    return None


def hour(value):
    value = optional(value)
    if value is None:
        return None
    if ":" not in value:
        return None
    first, rest = value.split(":", 1)
    try:
        parsed = time.fromisoformat(f"{first.zfill(2)}:{rest}")
        return parsed if parsed.tzinfo is None else None
    except ValueError:
        return None


def branch_code(value):
    ascii_name = "".join(
        char for char in unicodedata.normalize("NFKD", clean(value))
        if not unicodedata.combining(char)
    )
    return BRANCHES.get(" ".join(ascii_name.casefold().split()))


def file_hash(path):
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def prepare(path, delimiter):
    """Devuelve filas listas para TiDB y conteos sin información personal."""
    counts = Counter()
    branches = Counter()
    rows = []
    seen = set()
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle, delimiter=delimiter)
        required = {
            "id_lg", "Usuario", "Fecha", "Hora", "Placa", "Modelo", "Nveh",
            "Nombre", "Documento", "Correo", "Telefono", "TipoProblema",
            "SuptipoProblema", "TipoLlamada", "Sede", "Comentarios",
            "FechaRegistro", "Edicion", "FechaModificado", "FechaEliminado",
            "UsuarioEditor",
        }
        if required - set(reader.fieldnames or []):
            raise ValueError(f"Faltan columnas: {sorted(required - set(reader.fieldnames or []))}")
        if len(reader.fieldnames) != len(set(reader.fieldnames)):
            raise ValueError('Hay encabezados CSV duplicados.')
        for number, row in enumerate(reader, start=2):
            if None in row or any(value is None for value in row.values()):
                raise ValueError(f'Fila CSV irregular o columnas desplazadas: {number}')
            try:
                legacy_id = int(clean(row["id_lg"]))
            except (TypeError, ValueError) as exc:
                raise ValueError(f"ID inválido en fila CSV {number}") from exc
            if legacy_id <= 0 or legacy_id in seen:
                raise ValueError(f"ID duplicado o inválido en fila CSV {number}")
            seen.add(legacy_id)
            code = branch_code(row["Sede"])
            scheduled_date = day(row["Fecha"])
            created_date = day(row["FechaRegistro"])
            if code is None or scheduled_date is None or created_date is None:
                raise ValueError(f"Sede/fecha sin convertir en fila CSV {number}")
            # No fingir una hora ni una fecha de cancelación/modificación.
            if any(optional(row[field]) for field in
                   ("FechaEliminado", "FechaModificado", "Edicion", "UsuarioEditor")):
                raise ValueError(f"Metadatos históricos adicionales en fila CSV {number}; revisar mapeo.")
            scheduled_time = hour(row["Hora"])
            if scheduled_time is None and optional(row["Hora"]) is not None:
                raise ValueError(f"Hora no reconocida en fila CSV {number}")
            plate, name, phone = (optional(row[field]) or "" for field in ("Placa", "Nombre", "Telefono"))
            document = optional(row["Documento"])
            limits = (
                ("Placa", plate, 64), ("Nombre", name, 255), ("Telefono", phone, 40),
                ("Correo", optional(row["Correo"]), 254), ("Modelo", optional(row["Modelo"]), 120),
                ("Nveh", optional(row["Nveh"]), 255),
                ("TipoProblema", optional(row["TipoProblema"]), 120),
                ("SuptipoProblema", optional(row["SuptipoProblema"]), 160),
                ("TipoLlamada", optional(row["TipoLlamada"]), 180),
                ("Usuario", optional(row["Usuario"]), 100),
            )
            for field, value, maximum in limits:
                if value is not None and len(value) > maximum:
                    raise ValueError(f"{field} excede destino en fila CSV {number}")
            if document and len(document) > 24:
                counts["documento_extenso"] += 1
            for field, value in (("placa_faltante", plate), ("nombre_faltante", name), ("telefono_faltante", phone)):
                if not value:
                    counts[field] += 1
            if scheduled_time is None:
                counts["sin_hora"] += 1
            branches[code] += 1
            rows.append({
                "id": legacy_id,
                "legacy_id_lg": legacy_id,
                "branch_code": code,
                "scheduled_date": scheduled_date,
                "scheduled_time": scheduled_time,
                "status": "scheduled",
                "plate": plate, "customer_name": name,
                "document_number": document if document is None or len(document) <= 24 else None,
                "legacy_document_number_raw": document if document and len(document) > 24 else None,
                "phone": phone,
                "email": optional(row["Correo"]),
                "vehicle_model": optional(row["Modelo"]),
                "legacy_nveh": clean(row["Nveh"]) or None,
                "service_level_1_snapshot": clean(row["TipoProblema"]) or None,
                "service_level_2_snapshot": clean(row["SuptipoProblema"]) or None,
                "service_level_3_snapshot": clean(row["TipoLlamada"]) or None,
                "comments": clean(row["Comentarios"]) or None,
                "created_date": created_date,
                "created_time": None,
                "legacy_created_by_name": optional(row["Usuario"]),
                "legacy_scheduled_date_text": clean(row["Fecha"]),
                "legacy_scheduled_time_text": clean(row["Hora"]),
                "legacy_created_date_text": clean(row["FechaRegistro"]),
                "legacy_branch_name": clean(row["Sede"]),
            })
    counts["filas"] = len(rows)
    return rows, dict(counts), dict(branches)


def existing_data(connection):
    from sqlalchemy import text
    branches = {row.code: int(row.id) for row in connection.execute(
        text("SELECT id, code FROM branches")
    )}
    existing = {int(row.id): (int(row.legacy_id_lg) if row.legacy_id_lg is not None else None)
                for row in connection.execute(text("SELECT id, legacy_id_lg FROM appointments"))}
    imported = {legacy_id for legacy_id in existing.values() if legacy_id is not None}
    return branches, existing, imported


def plan_ids(rows, existing, imported):
    reserved = set(existing)
    max_id = max(max(reserved, default=0), max((row["id"] for row in rows), default=0))
    high = max_id
    remapped = 0
    pending = []
    for row in rows:
        if row["legacy_id_lg"] in imported:
            continue
        if row["id"] in reserved:
            high += 1
            row["id"] = high
            remapped += 1
        reserved.add(row["id"])
        pending.append(row)
    return pending, remapped


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--csv", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--delimiter", choices=(",", ";"), default=",")
    parser.add_argument("--offline", action="store_true", help="Solo CSV, sin consultar TiDB.")
    parser.add_argument("--apply", action="store_true", help="Importar a TiDB; requiere digest y nombre de base.")
    parser.add_argument("--expected-sha256", default="")
    parser.add_argument("--database", default="", help="Nombre esperado de la base TiDB.")
    args = parser.parse_args()
    if args.apply and args.offline:
        parser.error("--apply no se puede combinar con --offline")
    if args.apply and (not args.expected_sha256 or not args.database):
        parser.error("--apply requiere --expected-sha256 y --database")

    source_hash = file_hash(args.csv)
    if args.apply and source_hash != args.expected_sha256:
        raise ValueError("El CSV cambió desde la previsualización.")
    rows, counts, branches_count = prepare(args.csv, args.delimiter)
    if not rows:
        raise ValueError('CSV vacio; detener antes de importar.')
    report = {"sha256": source_hash, "conteos": counts, "sedes": branches_count,
              "nota": "Previsualización; aún no se escribió en TiDB."}
    if not args.offline:
        from app.database import get_database_settings, get_engine
        settings = get_database_settings()
        if args.database and settings.tidb_database != args.database:
            raise ValueError("El nombre de base no coincide con la configuración.")
        from sqlalchemy import text
        engine = get_engine()
        with engine.connect() as connection:
            if args.database and connection.execute(text('SELECT DATABASE()')).scalar_one() != args.database:
                raise ValueError('La base realmente seleccionada no coincide con --database.')
            branch_ids, existing, imported = existing_data(connection)
        if set(branches_count) - set(branch_ids):
            raise ValueError("Una sede del CSV no existe en TiDB.")
        pending, remapped = plan_ids(rows, existing, imported)
        report.update({"ya_importadas": len(rows) - len(pending),
                       "pendientes": len(pending), "ids_remapeados": remapped})
        if args.apply:
            statement = text(
                f"INSERT INTO appointments ({', '.join(COLUMNS)}) "
                f"VALUES ({', '.join(':' + column for column in COLUMNS)})"
            )
            for index in range(0, len(pending), 300):
                batch = pending[index:index + 300]
                for row in batch:
                    row["branch_id"] = branch_ids[row.pop("branch_code")]
                with engine.begin() as connection:
                    connection.execute(statement, batch)
            # TiDB puede conservar IDs automáticos en caché de otros nodos.
            # Limpiarla antes de volver a habilitar la creación de citas.
            with engine.begin() as connection:
                connection.execute(text("ALTER TABLE appointments AUTO_INCREMENT = 0"))
            report["nota"] = "Carga terminada y caché de IDs reiniciada. Conciliar conteos antes de reiniciar la API."
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()

