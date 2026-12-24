"""Pruebas aisladas; solo SQLite en memoria y CSV sinteticos temporales."""
import csv
from datetime import date, time
from pathlib import Path
from types import SimpleNamespace
import sys
import tempfile
import unittest
from unittest.mock import patch

from sqlalchemy import Column, Date, ForeignKey, Integer, MetaData, Table, Text, Time, create_engine, event, text

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'migrations'))
import reset_trial_appointments as reset
from import_legacy import COLUMNS, prepare
from preview_legacy import FIELDS
from reconcile_legacy import reconcile


class ReloadTests(unittest.TestCase):
    def setUp(self):
        self.engine = create_engine('sqlite://')
        event.listen(self.engine, 'connect', lambda conn, _: conn.execute('PRAGMA foreign_keys=ON'))
        meta = MetaData()
        self.branches = Table('branches', meta, Column('id', Integer, primary_key=True), Column('code', Text))
        self.users = Table('app_users', meta, Column('id', Integer, primary_key=True), Column('username', Text))
        columns = []
        for key in COLUMNS:
            kind = Integer if key in ('id', 'legacy_id_lg', 'branch_id') else Date if key in ('scheduled_date', 'created_date') else Time if key in ('scheduled_time', 'created_time') else Text
            columns.append(Column(key, kind, primary_key=key == 'id'))
        columns.append(Column('rescheduled_from_appointment_id', Integer, ForeignKey('appointments.id')))
        self.appointments = Table('appointments', meta, *columns)
        self.audit = Table('appointment_audit', meta, Column('id', Integer, primary_key=True), Column('appointment_id', Integer, ForeignKey('appointments.id')))
        self.holds = Table('slot_holds', meta, Column('id', Integer, primary_key=True), Column('branch_id', Integer, ForeignKey('branches.id')))
        meta.create_all(self.engine)
        self.source = []
        for number in (1, 2):
            row = dict.fromkeys(COLUMNS)
            row.update(id=number, legacy_id_lg=number, branch_id=1, scheduled_date=date(2026, 1, 5),
                       scheduled_time=time(8, 15, 0, 123456), created_date=date(2026, 1, 1),
                       status='scheduled', plate='SYNTHETIC', customer_name='Fixture', phone='')
            self.source.append({**row, 'branch_code': 'PAN'})
        with self.engine.begin() as conn:
            conn.execute(self.branches.insert(), {'id': 1, 'code': 'PAN'})
            conn.execute(self.users.insert(), {'id': 1, 'username': 'synthetic_admin'})
            for row in self.source:
                conn.execute(self.appointments.insert(), {k: row[k] for k in COLUMNS})
            conn.execute(text('UPDATE appointments SET rescheduled_from_appointment_id=1 WHERE id=2'))
            conn.execute(self.audit.insert(), {'id': 1, 'appointment_id': 1})
            conn.execute(self.holds.insert(), {'id': 1, 'branch_id': 1})

    def tearDown(self):
        self.engine.dispose()

    def test_preview_has_no_writes(self):
        commands = []
        event.listen(self.engine, 'before_cursor_execute', lambda c, cursor, statement, parameters, context, many: commands.append(statement.lstrip().split()[0].upper()))
        with self.engine.connect() as conn:
            _, report = reset.preview(conn)
        self.assertEqual(report['a_retirar']['appointments'], 2)
        self.assertFalse(set(commands) & {'DELETE', 'UPDATE', 'INSERT', 'DROP', 'ALTER'})

    def test_clear_self_reference_audit_and_holds_preserves_configuration(self):
        with self.engine.begin() as conn:
            before, report = reset.preview(conn)
            after = reset.clear_reviewed(conn, report['state_sha256'])
        with self.engine.connect() as conn:
            self.assertEqual(reset.inventory(conn), after)
        self.assertTrue(all(after[name]['count'] == 0 for name in reset.TARGETS))
        self.assertEqual(before['app_users'], after['app_users'])
        self.assertEqual(before['branches'], after['branches'])

    def test_changed_review_is_rejected_before_deleting(self):
        with self.engine.connect() as conn:
            _, report = reset.preview(conn)
        with self.engine.begin() as conn:
            conn.execute(text("UPDATE app_users SET username='changed' WHERE id=1"))
        with self.assertRaisesRegex(ValueError, 'cambio'):
            with self.engine.begin() as conn:
                reset.clear_reviewed(conn, report['state_sha256'])
        with self.engine.connect() as conn:
            self.assertEqual(conn.execute(text('SELECT COUNT(*) FROM appointments')).scalar_one(), 2)

    def test_unknown_dependence_blocks_preview(self):
        with self.engine.begin() as conn:
            conn.execute(text('CREATE TABLE unexpected (id INTEGER PRIMARY KEY, appointment_id INTEGER REFERENCES appointments(id))'))
        with self.engine.connect() as conn:
            with self.assertRaisesRegex(ValueError, 'Dependencia externa'):
                reset.preview(conn)

    def test_unexpected_configuration_change_rolls_back_all_deletes(self):
        with self.engine.begin() as conn:
            conn.execute(text("CREATE TRIGGER unexpected_change AFTER DELETE ON appointments BEGIN UPDATE app_users SET username='changed'; END"))
            before, report = reset.preview(conn)
        with self.assertRaisesRegex(ValueError, 'Configuracion alterada'):
            with self.engine.begin() as conn:
                reset.clear_reviewed(conn, report['state_sha256'])
        with self.engine.connect() as conn:
            self.assertEqual(reset.inventory(conn), before)

    def test_reconciliation_preserves_fractional_original_time_and_detects_changes(self):
        with self.engine.connect() as conn:
            self.assertTrue(reconcile(conn, self.source)['coincide_completamente'])
        with self.engine.begin() as conn:
            conn.execute(self.appointments.update().where(self.appointments.c.id == 1).values(scheduled_time=time(8, 0)))
        with self.engine.connect() as conn:
            report = reconcile(conn, self.source)
        self.assertFalse(report['coincide_completamente'])
        self.assertEqual(report['columnas_con_diferencias'], {'scheduled_time': 1})

    def test_irregular_csv_and_duplicate_header_are_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'fixture.csv'
            for headers, row, message in ((FIELDS, ['1'] * (len(FIELDS) + 1), 'irregular'),
                                           ((*FIELDS, FIELDS[0]), ['1'] * (len(FIELDS) + 1), 'duplicados')):
                with path.open('w', newline='', encoding='utf-8') as handle:
                    writer = csv.writer(handle)
                    writer.writerow(headers)
                    writer.writerow(row)
                with self.assertRaisesRegex(ValueError, message):
                    prepare(path, ',')

    def test_apply_requires_scope_and_pause_before_connecting(self):
        with patch.object(reset, 'private_report', side_effect=lambda value: value), \
             patch.object(reset, 'get_database_settings', return_value=SimpleNamespace(tidb_database='fixture')), \
             patch.object(reset, 'file_hash', return_value='fixturehash'), \
             patch.object(reset, 'prepare', return_value=([{}], {}, {})), \
             patch.object(reset, 'get_engine') as engine, \
             patch.object(sys, 'argv', ['reset', '--apply', '--database', 'fixture', '--csv', 'fixture.csv',
                                      '--expected-sha256', 'fixturehash', '--out', 'fixture.json']):
            with self.assertRaises(SystemExit) as result:
                reset.main()
            self.assertEqual(result.exception.code, 2)
            engine.assert_not_called()


if __name__ == '__main__':
    unittest.main()
