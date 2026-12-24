"""Concilia el CSV con TiDB sin modificar datos ni publicar registros personales."""
import argparse
from collections import Counter
from datetime import date, time, timedelta
import json
from pathlib import Path

from sqlalchemy import text
from import_legacy import COLUMNS, file_hash, prepare
from app.database import get_database_settings, get_engine
from reset_trial_appointments import private_report, verify_database


def database_time(value):
    if isinstance(value, timedelta):
        seconds = int(value.total_seconds())
        return time(seconds // 3600, seconds % 3600 // 60, seconds % 60, value.microseconds)
    if isinstance(value, str):
        return time.fromisoformat(value)
    return value


def reconcile(connection, rows):
    branches = {r.code: int(r.id) for r in connection.execute(text('SELECT id,code FROM branches'))}
    expected = {}
    for row in rows:
        value = {k: row[k] for k in COLUMNS if k != 'branch_id'}
        value['branch_id'] = branches[row['branch_code']]
        expected[row['legacy_id_lg']] = value
    seen = set()
    differences = Counter()
    counts = Counter()
    actual_branches = Counter()
    branch_codes = {value: key for key, value in branches.items()}
    for raw in connection.execute(text('SELECT ' + ','.join(COLUMNS) + ' FROM appointments ORDER BY id')).mappings():
        value = dict(raw)
        counts['destino'] += 1
        legacy_id = value['legacy_id_lg']
        if legacy_id is None:
            counts['citas_v2_fuera_del_csv'] += 1
            continue
        actual_branches[branch_codes[value['branch_id']]] += 1
        if legacy_id in seen:
            counts['ids_legacy_duplicados'] += 1
        seen.add(legacy_id)
        if legacy_id not in expected:
            counts['historicas_fuera_del_csv'] += 1
            continue
        for key in ('scheduled_time', 'created_time'):
            value[key] = database_time(value[key])
        for key in ('scheduled_date', 'created_date'):
            if isinstance(value[key], str):
                value[key] = date.fromisoformat(value[key])
        changed = [key for key in COLUMNS if value[key] != expected[legacy_id][key]]
        differences.update(changed)
        counts['filas_diferentes' if changed else 'filas_identicas'] += 1
    counts['faltantes_del_csv'] = len(set(expected) - seen)
    counts['origen'] = len(rows)
    ok = counts['filas_identicas'] == len(rows) == counts['destino'] and not any(
        counts[key] for key in ('filas_diferentes', 'faltantes_del_csv', 'historicas_fuera_del_csv',
                               'citas_v2_fuera_del_csv', 'ids_legacy_duplicados'))
    return {'coincide_completamente': ok, 'conteos': dict(counts),
            'columnas_con_diferencias': dict(differences), 'sedes_destino': dict(actual_branches),
            'nota': 'Las diferencias pueden deberse a pruebas/actividad posterior. Inspeccionar; nunca restaurar ni borrar automaticamente.'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--csv', type=Path, required=True)
    parser.add_argument('--database', required=True)
    parser.add_argument('--expected-sha256', required=True)
    parser.add_argument('--delimiter', choices=(',', ';'), default=',')
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    out = private_report(args.out)
    if get_database_settings().tidb_database != args.database:
        raise ValueError('Destino distinto del solicitado.')
    if file_hash(args.csv) != args.expected_sha256:
        raise ValueError('El CSV cambio desde su validacion.')
    rows, _, _ = prepare(args.csv, args.delimiter)
    if not rows:
        raise ValueError('CSV vacio.')
    with get_engine().connect() as connection:
        verify_database(connection, args.database)
        report = reconcile(connection, rows)
    report.update({'base': args.database, 'sha256': args.expected_sha256})
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
    print(json.dumps(report, ensure_ascii=False, indent=2))
    if not report['coincide_completamente']:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
