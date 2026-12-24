import 'dart:async';

import 'package:citas_motos_web/api/citas_api.dart';
import 'package:citas_motos_web/citas_theme.dart';
import 'package:citas_motos_web/screens/planner_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class PlannerFixture extends CitasApi {
  final requests = <(int, Completer<PlannerData>)>[];
  @override
  Future<List<BranchOption>> getBranches() async => const [
    BranchOption(id: 1, code: 'SUR', name: 'Surquillo'),
    BranchOption(id: 2, code: 'SM', name: 'San Miguel'),
    BranchOption(id: 3, code: 'PAN', name: 'Panama'),
  ];

  @override
  Future<PlannerData> getPlanner(int branchId) {
    final pending = Completer<PlannerData>();
    requests.add((branchId, pending));
    return pending.future;
  }
}

PlannerData fixtureDay(int branchId, String plate, {List<String> warnings = const [], bool lunch = false}) => PlannerData.fromJson({
  'lunch_warnings': warnings,
  'days': [{
    'date': '2027-01-04', 'total': 1,
    'slots': [{
      'start_time': '08:00:00', 'capacity': 2, 'held': 0,
      'available_spaces': 1, 'bookable': true,
      if (lunch) 'lunch_periods': [
        {'space': 1, 'start': '08:00', 'end': '08:40'},
        {'space': 2, 'start': '08:00', 'end': '08:20'},
      ],
      'appointments': [{'id': branchId, 'branch_id': branchId, 'plate': plate,
        'scheduled_date': '2027-01-04', 'scheduled_time': '08:00:00'}],
    }],
  }],
});

void main() {
  testWidgets('Planner ignora respuestas anteriores y conserva la cuadrícula al actualizar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = PlannerFixture();
    addTearDown(api.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: citasTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: PlannerScreen(
        api: api,
        user: const ApiUser(id: 1, username: 'fixture', displayName: 'Operador',
          role: 'superadmin', mustChangePassword: false, canExport: true),
        onLogout: () async {},
      ),
    ));
    await tester.pump();
    expect(find.bySemanticsLabel('Cargando planner…'), findsOneWidget);
    expect(find.byType(ShaderMask), findsNothing);
    final selector = find.byWidgetPredicate((widget) => widget is DropdownButtonFormField<BranchOption>);
    void select(int index) {
      final dropdown = tester.widget<DropdownButton<BranchOption>>(find.descendant(
        of: selector, matching: find.byWidgetPredicate((widget) => widget is DropdownButton<BranchOption>)));
      dropdown.onChanged!(dropdown.items![index].value);
    }
    select(1);
    await tester.pump();
    select(2);
    await tester.pump();
    expect(api.requests.map((request) => request.$1), [1, 2, 3]);
    api.requests[2].$2.complete(fixtureDay(3, 'NUEVA'));
    await tester.pumpAndSettle();
    api.requests[0].$2.complete(fixtureDay(1, 'ANTERIOR', lunch: true, warnings: ['Aviso obsoleto']));
    api.requests[1].$2.complete(fixtureDay(2, 'OBSOLETA'));
    await tester.pumpAndSettle();
    expect(find.text('NUEVA'), findsOneWidget);
    expect(find.text('ANTERIOR'), findsNothing);
    expect(find.text('OBSOLETA'), findsNothing);
    expect(find.text('Aviso obsoleto'), findsNothing);
    expect(find.byWidgetPredicate((w) => w is Tooltip && (w.message?.startsWith('Almuerzo') ?? false)), findsNothing);

    await tester.tap(find.text('Actualizar'));
    await tester.pump();
    expect(find.text('NUEVA'), findsOneWidget);
    expect(find.bySemanticsLabel('Cargando planner…'), findsNothing);
    api.requests.last.$2.completeError(StateError('fixture'));
    await tester.pump();
    expect(find.text('Reintentar'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    api.requests.last.$2.complete(PlannerData.fromJson({'days': []}));
    await tester.pumpAndSettle();
    expect(find.text('No hay días para mostrar.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final role in ['superadmin', 'supervisor', 'operator']) {
    testWidgets('Aviso y marcas de almuerzo para $role', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = PlannerFixture();
      addTearDown(api.dispose);
      int? destination;
      await tester.pumpWidget(MaterialApp(
        theme: citasTheme(),
        home: PlannerScreen(
          api: api,
          user: ApiUser(id: 1, username: 'fixture', displayName: 'Operador',
            role: role, mustChangePassword: false, canExport: true),
          onLogout: () async {},
          onConfigureLunch: (branchId) => destination = branchId,
        ),
      ));
      await tester.pump();
      void resolve(String warning) =>
        api.requests.last.$2.complete(fixtureDay(1, 'DEMO', lunch: true, warnings: [warning]));
      resolve('Primer aviso');
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is Tooltip &&
        (w.message?.startsWith('Almuerzo') ?? false)), findsNWidgets(2));
      expect(find.text('+'), findsOneWidget);
      if (role == 'operator') {
        expect(find.text('Primer aviso'), findsNothing);
      } else {
        expect(find.text('Primer aviso'), findsOneWidget);
        await tester.pump(const Duration(seconds: 29));
        expect(find.text('Primer aviso'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Primer aviso'), findsNothing);

        await tester.tap(find.text('Actualizar'));
        resolve('Segundo aviso');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Cerrar aviso de almuerzo'));
        await tester.pump();
        expect(find.text('Segundo aviso'), findsNothing);

        await tester.tap(find.text('Actualizar'));
        resolve('Tercer aviso');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Actualizar'));
        resolve('Aviso reemplazado');
        await tester.pumpAndSettle();
        expect(find.text('Tercer aviso'), findsNothing);
        expect(find.text('Aviso reemplazado'), findsOneWidget);
        await tester.tap(find.text('Configurar almuerzo'));
        await tester.pump();
        expect(destination, 1);
        expect(find.text('Aviso reemplazado'), findsNothing);
        await tester.tap(find.text('Actualizar'));
        resolve('Aviso al salir');
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 31));
      expect(tester.takeException(), isNull);
    });
  }
}
