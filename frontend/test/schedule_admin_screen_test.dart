import 'package:citas_motos_web/api/citas_api.dart';
import 'package:citas_motos_web/screens/schedule_admin_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FixtureApi extends CitasApi {
  FixtureApi({this.saturdayOpen = true});
  final bool saturdayOpen;
  Map<String, dynamic>? saved;

  @override
  Future<void> saveSchedule(int branchId, Map<String, dynamic> payload) async {
    saved = payload;
  }

  @override
  Future<List<BranchOption>> getBranches() async => const [
    BranchOption(id: 1, code: 'FIXTURE', name: 'Fixture'),
  ];

  @override
  Future<List<Map<String, dynamic>>> getClosures(int branchId) async => [];

  @override
  Future<List<Map<String, dynamic>>> getSchedules(int branchId) async {
    final today = limaToday();
    return [
      {
        'valid_from': plannerDate(today.add(const Duration(days: 1))),
        'valid_to': null,
        'days': [
          {'weekday': 1, 'is_open': true, 'opens_at': '09:30:00',
           'closes_at': '18:00:00', 'interval_minutes': 20, 'capacity_per_interval': 2},
        ],
      },
      {
        'valid_from': plannerDate(today.subtract(const Duration(days: 1))),
        'valid_to': plannerDate(today),
        'days': [
          {'weekday': 1, 'is_open': true, 'opens_at': '07:15:00',
           'closes_at': '17:45:00', 'interval_minutes': 15, 'capacity_per_interval': 3},
          {'weekday': 6, 'is_open': saturdayOpen,
           'opens_at': saturdayOpen ? '08:30:00' : null,
           'closes_at': saturdayOpen ? '12:30:00' : null,
           'interval_minutes': 30, 'capacity_per_interval': 4},
        ],
      },
    ];
  }
}

void main() {
  testWidgets('Precarga la version vigente y no la futura', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ScheduleAdminScreen(api: FixtureApi()))));
    await tester.pumpAndSettle();
    final values = tester.widgetList<TextFormField>(find.byType(TextFormField))
      .map((field) => field.controller!.text).toList();
    expect(values, ['07:15', '17:45', '3', '08:30', '12:30', '4']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Precarga sabado cerrado sin interpretar horas nulas', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ScheduleAdminScreen(api: FixtureApi(saturdayOpen: false)))));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    expect(find.byType(TextFormField), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Configura el tercer espacio y valida la alineación antes de guardar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = FixtureApi();
    addTearDown(api.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ScheduleAdminScreen(api: api))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Almuerzo · Lunes a viernes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Configurar almuerzo del espacio 3'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
    await tester.enterText(fields.at(0), '12:05');
    await tester.enterText(fields.at(1), '13:00');
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('Inicio y fin deben coincidir con los tramos desde la apertura.'), findsOneWidget);
    await tester.enterText(fields.at(0), '12:15');
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guardar horario'));
    await tester.tap(find.text('Guardar horario'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(api.saved!['weekdays']['lunch_periods'], [
      {'space': 3, 'start': '12:15', 'end': '13:00'},
    ]);
    expect(api.saved!['saturday']['lunch_periods'], isNull);
    expect(tester.takeException(), isNull);
  });
}
