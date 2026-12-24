"""Previsualiza o retira TODAS las citas de prueba; preserva la configuracion.

No importa datos ni crea respaldos. --apply exige confirmar pausa, alcance y
la huella de una previsualizacion reciente. No usar si existen citas reales v2.
"""
import argparse
from datetime import datetime
import hashlib
import json
from pathlib import Path
from zoneinfo import ZoneInfo

from sqlalchemy import inspect, text
from import_legacy import BACKEND, file_hash, prepare
from app.database import get_database_settings, get_engine

TARGETS = ('appointments', 'appointment_audit', 'slot_holds')


def private_report(path):
    path = path.resolve()
    if not path.is_relative_to((BACKEND / 'legacy_import').resolve()):
        raise ValueError('Guardar reportes dentro de backend/legacy_import/ (ignorado por Git).')
    return path


def inventory(connection):
    """Solo SELECT/metadatos; huellas sin exportar registros ni credenciales."""
    inspector = inspect(connection)
    names = sorted(inspector.get_table_names())
    if not set(TARGETS).issubset(names):
        raise ValueError('Faltan tablas de citas esperadas.')
    quote = connection.dialect.identifier_preparer.quote
    result = {}
    for name in names:
        for fk in inspector.get_foreign_keys(name):
            if fk['referred_table'] in TARGETS and name not in TARGETS:
                raise ValueError('Dependencia externa no contemplada: ' + name)
        keys = inspector.get_pk_constraint(name)['constrained_columns']
        if not keys:
            raise ValueError('Tabla sin clave primaria: ' + name)
        sql = f'SELECT * FROM {quote(name)} ORDER BY ' + ','.join(quote(k) for k in keys)
        digest = hashlib.sha256()
        count = 0
        with connection.execute(text(sql)).mappings() as rows:
            for row in rows:
                encoded = json.dumps(dict(row), default=str, sort_keys=True, ensure_ascii=False, separators=(',', ':'))
                digest.update(encoded.encode('utf-8') + b'\n')
                count += 1
        result[name] = {'count': count, 'sha256': digest.hexdigest()}
    return result


def state_hash(state):
    return hashlib.sha256(json.dumps(state, sort_keys=True).encode()).hexdigest()


def verify_database(connection, expected):
    if connection.execute(text('SELECT DATABASE()')).scalar_one() != expected:
        raise ValueError('La base seleccionada realmente por la conexion no coincide.')


def preview(connection):
    state = inventory(connection)
    v2 = connection.execute(text('SELECT COUNT(*) FROM appointments WHERE legacy_id_lg IS NULL')).scalar_one()
    return state, {
        'state_sha256': state_hash(state),
        'a_retirar': {name: state[name]['count'] for name in TARGETS},
        'citas_creadas_v2_a_clasificar': v2,
        'tablas_preservadas': sorted(set(state) - set(TARGETS)),
        'advertencia': 'Detener si alguna cita es real y existe exclusivamente en v2. No se deduce su naturaleza por su ID.',
    }


def clear_reviewed(connection, reviewed_hash):
    # La pausa de todos los escritores es un requisito externo; este bloqueo no la sustituye.
    if connection.dialect.name == 'mysql':
        connection.execute(text('SELECT id FROM branches ORDER BY id FOR UPDATE')).all()
    before = inventory(connection)
    if state_hash(before) != reviewed_hash:
        raise ValueError('El destino cambio desde la previsualizacion. Revisar de nuevo; no se borro nada.')
    connection.execute(text('DELETE FROM appointment_audit'))
    connection.execute(text('DELETE FROM slot_holds'))
    connection.execute(text('UPDATE appointments SET rescheduled_from_appointment_id=NULL WHERE rescheduled_from_appointment_id IS NOT NULL'))
    connection.execute(text('DELETE FROM appointments'))
    after = inventory(connection)
    if any(after[name]['count'] for name in TARGETS):
        raise ValueError('Limpieza incompleta; se revierte la transaccion.')
    if any(after[name] != before[name] for name in before if name not in TARGETS):
        raise ValueError('Configuracion alterada; se revierte la transaccion.')
    return after


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--database', required=True)
    parser.add_argument('--csv', type=Path, required=True)
    parser.add_argument('--expected-sha256', required=True)
    parser.add_argument('--delimiter', choices=(',', ';'), default=',')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--apply', action='store_true')
    parser.add_argument('--expected-state-sha256')
    parser.add_argument('--writers-stopped', action='store_true')
    parser.add_argument('--all-appointments-are-test', action='store_true')
    args = parser.parse_args()
    out = private_report(args.out)
    if get_database_settings().tidb_database != args.database:
        raise ValueError('La base configurada no coincide con --database.')
    if file_hash(args.csv) != args.expected_sha256:
        raise ValueError('El CSV cambio desde su validacion.')
    rows, counts, branches = prepare(args.csv, args.delimiter)
    if not rows:
        raise ValueError('CSV vacio: detener antes de retirar citas.')
    if args.apply and not (args.expected_state_sha256 and args.writers_stopped and args.all_appointments_are_test):
        parser.error('--apply requiere --expected-state-sha256, --writers-stopped y --all-appointments-are-test')
    engine = get_engine()
    report = {'fecha_lima': datetime.now(ZoneInfo('America/Lima')).isoformat(),
              'base': args.database, 'csv_sha256': args.expected_sha256,
              'origen': counts, 'sedes_origen': branches}
    out.parent.mkdir(parents=True, exist_ok=True)

    def save(stage):
        report['etapa'] = stage
        out.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')

    with engine.connect() as connection:
        verify_database(connection, args.database)
        available = {r.code for r in connection.execute(text('SELECT code FROM branches'))}
        if set(branches) - available:
            raise ValueError('Una sede del CSV no existe en el destino.')
        _, details = preview(connection)
    report.update(details)
    if not args.apply:
        save('previsualizacion_sin_escrituras_en_TiDB')
        print(json.dumps(report, ensure_ascii=False, indent=2))
        return
    if details['state_sha256'] != args.expected_state_sha256:
        raise ValueError('Previsualizacion obsoleta. No se borro nada.')
    save('aplicacion_iniciada_sin_commit_confirmado')
    with engine.begin() as connection:
        verify_database(connection, args.database)
        expected = clear_reviewed(connection, args.expected_state_sha256)
    save('commit_terminado_verificacion_pendiente_no_repetir_limpieza')
    with engine.connect() as connection:
        verify_database(connection, args.database)
        actual = inventory(connection)
    if actual != expected:
        raise ValueError('Estado distinto tras COMMIT. Inspeccionar; NO repetir automaticamente.')
    report['despues'] = {name: actual[name]['count'] for name in TARGETS}
    report['configuracion_preservada'] = True
    save('limpieza_confirmada_tras_commit')
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
