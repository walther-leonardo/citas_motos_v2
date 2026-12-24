"""Diagnóstico local del CSV legacy; no escribe en TiDB ni publica datos personales."""

import argparse
import csv
from collections import Counter
from datetime import datetime, time
import json
from pathlib import Path
import unicodedata


FIELDS = (
    "id_lg", "Usuario", "Fecha", "Hora", "Placa", "Modelo", "Nveh",
    "Nombre", "Documento", "Correo", "Telefono", "TipoProblema",
    "SuptipoProblema", "TipoLlamada", "Sede", "Comentarios", "FechaRegistro",
    "Edicion", "FechaModificado", "FechaEliminado", "UsuarioEditor",
)
BRANCHES = {
    "panama": "PAN",
    "san miguel": "SM",
    "sm mml": "SM_MML",
    "surquillo": "SUR",
}
LENGTHS = {
    "Placa": 64, "Nombre": 255, "Documento": 24, "Telefono": 40,
    "Correo": 254, "Modelo": 120, "Nveh": 255,
    "TipoProblema": 120, "SuptipoProblema": 160,
    "TipoLlamada": 180, "Usuario": 100, "Sede": 100,
}
DATE_FORMATS = ("%Y-%m-%d", "%d-%m-%Y", "%d/%m/%Y")
EMPTY_MARKERS = {"", "vacio", ".", "..", "-", "null", "n/a", "s/d"}


def clean(value: str | None) -> str:
    return (value or "").strip()


def parse_date(value: str | None):
    raw = clean(value)
    for format_ in DATE_FORMATS:
        try:
            return datetime.strptime(raw, format_).date()
        except ValueError:
            continue
    return None


def parse_time(value: str | None) -> time | None:
    raw = clean(value)
    if not raw or ":" not in raw:
        return None
    hours, rest = raw.split(":", 1)
    try:
        parsed = time.fromisoformat(f"{hours.zfill(2)}:{rest}")
    except ValueError:
        return None
    return parsed if parsed.tzinfo is None else None


def branch_code(value: str | None) -> str | None:
    without_accents = "".join(
        char for char in unicodedata.normalize("NFKD", clean(value))
        if not unicodedata.combining(char)
    )
    return BRANCHES.get(" ".join(without_accents.casefold().split()))


def inspect(source: Path, report_dir: Path, delimiter: str) -> dict:
    report_dir.mkdir(parents=True, exist_ok=True)
    counts: Counter[str] = Counter()
    branches: Counter[str] = Counter()
    seen: set[int] = set()
    largest_id = 0
    issues_path = report_dir / "issues.csv"
    with source.open("r", encoding="utf-8-sig", newline="") as input_file:
        reader = csv.DictReader(input_file, delimiter=delimiter)
        missing = set(FIELDS) - set(reader.fieldnames or [])
        if missing:
            raise ValueError(f"Faltan columnas: {', '.join(sorted(missing))}")
        with issues_path.open("w", encoding="utf-8", newline="") as output:
            writer = csv.writer(output)
            writer.writerow(["fila_csv", "id_lg", "campo", "problema"])
            for line, row in enumerate(reader, start=2):
                counts["filas"] += 1
                row_id = clean(row.get("id_lg"))
                problems: list[tuple[str, str]] = []
                if None in row or any(value is None for value in row.values()):
                    problems.append(("CSV", "Fila irregular o columnas desplazadas"))
                try:
                    numeric_id = int(row_id)
                    if numeric_id <= 0:
                        raise ValueError
                except ValueError:
                    problems.append(("id_lg", "ID ausente o inválido"))
                else:
                    if numeric_id in seen:
                        problems.append(("id_lg", "ID duplicado"))
                    seen.add(numeric_id)
                    largest_id = max(largest_id, numeric_id)

                code = branch_code(row.get("Sede"))
                if code is None:
                    problems.append(("Sede", "Sede no reconocida"))
                else:
                    branches[code] += 1

                for field in ("Fecha", "FechaRegistro"):
                    if parse_date(row.get(field)) is None:
                        problems.append((field, "Fecha ausente o no interpretable"))
                if parse_time(row.get("Hora")) is None:
                    problems.append(("Hora", "Hora ausente o no interpretable"))
                for field in ("FechaModificado", "FechaEliminado"):
                    if clean(row.get(field)) and parse_date(row.get(field)) is None:
                        problems.append((field, "Fecha opcional no interpretable"))
                if clean(row.get("FechaEliminado")):
                    counts["canceladas_marcadas"] += 1
                for field in ("Placa", "Nombre", "Telefono"):
                    if clean(row.get(field)).casefold() in EMPTY_MARKERS:
                        problems.append((field, "Dato requerido ausente"))
                for field, maximum in LENGTHS.items():
                    if len(clean(row.get(field))) > maximum:
                        problems.append((field, "Supera tamaño del campo destino"))

                if problems:
                    counts["filas_con_observaciones"] += 1
                    for field, reason in problems:
                        counts[f"observaciones_{field}"] += 1
                        writer.writerow([line, row_id if row_id.isdigit() else "", field, reason])
                else:
                    counts["filas_sin_observaciones"] += 1

    summary = {
        "origen": source.name,
        "conteos": dict(sorted(counts.items())),
        "filas_por_sede": dict(sorted(branches.items())),
        "id_maximo_observado": largest_id,
        "nota": "Solo diagnóstico: no se han importado citas a TiDB.",
    }
    (report_dir / "summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    return summary


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--csv", required=True, type=Path, help="CSV de la consulta 003_export_legacy.sql")
    parser.add_argument("--out", required=True, type=Path, help="Directorio privado para reportes")
    parser.add_argument("--delimiter", default=",", choices=[",", ";"])
    args = parser.parse_args()
    print(json.dumps(inspect(args.csv, args.out, args.delimiter), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()

