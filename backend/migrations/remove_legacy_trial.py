"""Retira solamente la cohorte importada desde un CSV legacy verificado."""

import argparse
import json

from import_legacy import file_hash, prepare


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--csv", required=True)
    parser.add_argument("--expected-sha256", required=True)
    parser.add_argument("--database", required=True)
    parser.add_argument("--expected-count", type=int, required=True)
    parser.add_argument("--apply", action="store_true", help="Borrar la cohorte tras las comprobaciones.")
    args = parser.parse_args()

    if file_hash(args.csv) != args.expected_sha256:
        raise ValueError("El CSV no coincide con el archivo de la carga.")
    rows, _, _ = prepare(args.csv, ",")
    source_ids = {row["legacy_id_lg"] for row in rows}
    if len(source_ids) != args.expected_count or not source_ids:
        raise ValueError("El conteo del CSV no coincide con el esperado.")

    from app.database import get_database_settings, get_engine
    from sqlalchemy import text

    if get_database_settings().tidb_database != args.database:
        raise ValueError("La base configurada no coincide con --database.")
    engine = get_engine()
    with engine.connect() as connection:
        imported = connection.execute(text("""
            SELECT id, legacy_id_lg, status, updated_at, cancelled_at,
                   rescheduled_from_appointment_id
            FROM appointments WHERE legacy_id_lg IS NOT NULL
        """)).mappings().all()
        audit_count = connection.execute(text("""
            SELECT COUNT(*) FROM appointment_audit audit
            JOIN appointments a ON a.id = audit.appointment_id
            WHERE a.legacy_id_lg IS NOT NULL
        """)).scalar_one()
        dependent_count = connection.execute(text("""
            SELECT COUNT(*) FROM appointments newer
            JOIN appointments older
              ON newer.rescheduled_from_appointment_id = older.id
            WHERE older.legacy_id_lg IS NOT NULL
        """)).scalar_one()

    if any(row["legacy_id_lg"] not in source_ids for row in imported):
        raise ValueError("Hay citas hist�ricas de otra fuente; no borrar.")
    if audit_count or dependent_count or any(
        row["status"] != "scheduled" or row["updated_at"] is not None
        or row["cancelled_at"] is not None
        or row["rescheduled_from_appointment_id"] is not None
        for row in imported
    ):
        raise ValueError("Hay citas hist�ricas editadas, auditadas o vinculadas; no borrar.")

    report = {"base": args.database, "csv_sha256": args.expected_sha256,
              "filas_fuente": len(source_ids), "filas_a_retirar": len(imported),
              "auditorias": audit_count, "citas_dependientes": dependent_count,
              "accion": "borrar" if args.apply else "simular"}
    print(json.dumps(report, ensure_ascii=False, indent=2))
    if not args.apply:
        return

    statement = text("DELETE FROM appointments WHERE id=:id AND legacy_id_lg=:legacy_id_lg")
    for start in range(0, len(imported), 300):
        batch = [{"id": row["id"], "legacy_id_lg": row["legacy_id_lg"]}
                 for row in imported[start:start + 300]]
        with engine.begin() as connection:
            result = connection.execute(statement, batch)
            if result.rowcount != len(batch):
                raise RuntimeError("El lote cambi� durante la limpieza; detener y revisar.")
    print(f"Retiradas {len(imported)} citas importadas; las citas v2 se conservaron.")


if __name__ == "__main__":
    main()

