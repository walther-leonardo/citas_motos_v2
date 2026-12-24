import 'package:flutter/material.dart';
import '../citas_theme.dart';
import '../api/citas_api.dart';

class ScheduleAdminScreen extends StatefulWidget {
  const ScheduleAdminScreen({required this.api, this.lunchBranchId, super.key});
  final int? lunchBranchId;
  final CitasApi api;
  @override
  State<ScheduleAdminScreen> createState() => _ScheduleAdminScreenState();
}

class _ScheduleAdminScreenState extends State<ScheduleAdminScreen> {
  List<BranchOption> _branches = [];
  BranchOption? _branch;
  List<Map<String, dynamic>> _versions = [], _closures = [];
  DateTime _validFrom = limaToday();
  DateTime _closureDate = limaToday();
  final _weekOpen = TextEditingController(text: '07:00');
  final _weekClose = TextEditingController(text: '18:00');
  final _satOpen = TextEditingController(text: '07:00');
  final _satClose = TextEditingController(text: '13:00');
  final _weekCapacity = TextEditingController(text: '2');
  final _satCapacity = TextEditingController(text: '2');
  final _closureReason = TextEditingController();
  int _weekInterval = 20, _satInterval = 20;
  bool _saturdayOpen = true, _busy = false;
  String? _error;
  final _form = GlobalKey<FormState>();
  final _weekLunchKey = GlobalKey(), _satLunchKey = GlobalKey();
  final _lunch = <bool, Map<int, LunchPeriod>>{false: {}, true: {}};
  final _originalLunch = <bool, Map<int, LunchPeriod>>{false: {}, true: {}};
  bool _scheduleLoaded = false;

  @override
  void initState() { super.initState(); _init(); }
  @override
  void dispose() {
    for (final c in [_weekOpen,_weekClose,_satOpen,_satClose,
      _weekCapacity,_satCapacity,_closureReason]) { c.dispose(); }
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final branches = await widget.api.getBranches();
      if (!mounted) return;
      setState(() {
        _branches = branches;
        _branch = branches.isEmpty ? null : branches.firstWhere(
          (branch) => branch.id == widget.lunchBranchId, orElse: () => branches.first);
      });
      await _load();
      if (mounted && widget.lunchBranchId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final target = (limaToday().weekday == DateTime.saturday
              ? _satLunchKey : _weekLunchKey).currentContext;
          if (target != null) Scrollable.ensureVisible(target, alignment: .2);
        });
      }
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
  }

  Future<void> _load() async {
    final branch = _branch;
    if (branch == null) return;
    setState(() { _busy = true; _error = null; _scheduleLoaded = false; });
    try {
      final versions = await widget.api.getSchedules(branch.id);
      final closures = await widget.api.getClosures(branch.id);
      if (!mounted || _branch?.id != branch.id) return;
      setState(() {
        _versions = versions;
        _closures = closures;
        _scheduleLoaded = true;
        _prefillSchedule();
      });
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  void _prefillSchedule() {
    for (final group in [false, true]) {
      _lunch[group] = {};
      _originalLunch[group] = {};
    }
    _weekOpen.text = '07:00';
    _weekClose.text = '18:00';
    _satOpen.text = '07:00';
    _satClose.text = '13:00';
    _weekCapacity.text = _satCapacity.text = '2';
    _weekInterval = _satInterval = 20;
    _saturdayOpen = true;
    final date = plannerDate(_validFrom);
    final eligible = _versions.where((version) =>
      version['valid_from'].toString().compareTo(date) <= 0 &&
      (version['valid_to'] == null ||
        version['valid_to'].toString().compareTo(date) >= 0)).toList()
      ..sort((a, b) => b['valid_from'].toString().compareTo(a['valid_from'].toString()));
    if (eligible.isEmpty) return;
    final days = (eligible.first['days'] as List).cast<Map<String, dynamic>>();
    for (final day in days) {
      if (day['weekday'] == 1 || day['weekday'] == 6) {
        final saturday = day['weekday'] == 6;
        final periods = lunchPeriodsFromJson(day['lunch_periods']);
        _lunch[saturday] = Map.of(periods);
        _originalLunch[saturday] = periods;
      }
      if (day['weekday'] == 1) {
        _weekOpen.text = day['opens_at'].toString().substring(0, 5);
        _weekClose.text = day['closes_at'].toString().substring(0, 5);
        _weekInterval = (day['interval_minutes'] as num).toInt();
        _weekCapacity.text = day['capacity_per_interval'].toString();
      } else if (day['weekday'] == 6) {
        _saturdayOpen = day['is_open'] == true;
        if (_saturdayOpen) {
          _satOpen.text = day['opens_at'].toString().substring(0, 5);
          _satClose.text = day['closes_at'].toString().substring(0, 5);
        }
        _satInterval = (day['interval_minutes'] as num).toInt();
        _satCapacity.text = day['capacity_per_interval'].toString();
      }
    }
  }

  String? _time(String? v) {
    if (v == null || !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v.trim())) {
      return 'Usa HH:MM (24 horas).';
    }
    return null;
  }
  String? _capacity(String? v) {
    final n = int.tryParse(v?.trim() ?? '');
    return n == null || n < 1 || n > 65535 ? 'Ingresa al menos 1 cupo.' : null;
  }
  Map<String,dynamic> _day(bool open, TextEditingController start,
      TextEditingController end, int minutes, TextEditingController capacity) => {
    'is_open': open, 'opens_at': open ? start.text.trim() : null,
    'closes_at': open ? end.text.trim() : null,
    'interval_minutes': minutes, 'capacity_per_interval': int.parse(capacity.text.trim()),
  };

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _branch == null) return;
    if (_weekOpen.text.trim().compareTo(_weekClose.text.trim()) >= 0 ||
        (_saturdayOpen && _satOpen.text.trim().compareTo(_satClose.text.trim()) >= 0)) {
      setState(() => _error = 'La hora de cierre debe ser posterior a la apertura.');
      return;
    }
    for (final saturday in [false, true]) {
      for (final entry in _lunch[saturday]!.entries) {
        if (_originalLunch[saturday]![entry.key] == entry.value) continue;
        final error = _lunchError(saturday, entry.key, entry.value);
        if (error != null) {
          setState(() => _error = '${saturday ? 'Sábado' : 'Lunes a viernes'} · Espacio ${entry.key}: $error');
          return;
        }
      }
    }
    final branch = _branch!;
    final confirmed = await showDialog<bool>(context: context, builder: (context) =>
      AlertDialog(title: const Text('Guardar horario'),
        content: Text('Sede: ${branch.name}\nVigente desde: ${plannerDate(_validFrom)}\n'
          'Lunes a viernes: ${_weekOpen.text}–${_weekClose.text} · \$_weekInterval min · ${_weekCapacity.text} cupos\n'
          'Sábado: ${_saturdayOpen ? "${_satOpen.text}–${_satClose.text} · \$_satInterval min · ${_satCapacity.text} cupos" : "Cerrado"}\n'
          'Domingo: cerrado.\n\nSi ya existe una versión con esta fecha se reemplazará.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Guardar')),
        ]));
    if (confirmed != true || !mounted) return;
    setState(() { _busy = true; _error = null; });
    try {
      await widget.api.saveSchedule(branch.id, {
        'valid_from': plannerDate(_validFrom),
        'weekdays': {..._day(true,_weekOpen,_weekClose,_weekInterval,_weekCapacity), ..._lunchPayload(false)},
        'saturday': {..._day(_saturdayOpen,_satOpen,_satClose,_satInterval,_satCapacity), ..._lunchPayload(true)},
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Horario guardado. Actualiza el planner para verlo.')));
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Map<String, dynamic> _lunchPayload(bool saturday) {
    final periods = _lunch[saturday]!;
    final original = _originalLunch[saturday]!;
    if (periods.length == original.length &&
        periods.entries.every((entry) => original[entry.key] == entry.value)) {
      return {};
    }
    return {'lunch_periods': [
      for (final entry in periods.entries)
        {'space': entry.key, 'start': entry.value.start, 'end': entry.value.end},
    ]};
  }

  String? _lunchError(bool saturday, int space, LunchPeriod period) {
    final opening = (saturday ? _satOpen : _weekOpen).text.trim();
    final closing = (saturday ? _satClose : _weekClose).text.trim();
    final interval = saturday ? _satInterval : _weekInterval;
    final capacity = int.tryParse((saturday ? _satCapacity : _weekCapacity).text.trim()) ?? 0;
    if (saturday && !_saturdayOpen) return 'El sábado está cerrado.';
    if (space > capacity) return 'El espacio supera los cupos configurados.';
    if ([opening, closing, period.start, period.end].any((value) => _time(value) != null)) {
      return 'Usa HH:MM y verifica el horario de apertura y cierre.';
    }
    if (period.start.compareTo(period.end) >= 0) {
      return 'El fin debe ser posterior al inicio.';
    }
    if (period.start.compareTo(opening) < 0 || period.end.compareTo(closing) > 0) {
      return 'El almuerzo debe quedar dentro del horario.';
    }
    int minutes(String value) => int.parse(value.substring(0, 2)) * 60 + int.parse(value.substring(3));
    if ([period.start, period.end].any((time) => (minutes(time) - minutes(opening)) % interval != 0)) {
      return 'Inicio y fin deben coincidir con los tramos desde la apertura.';
    }
    return null;
  }

  Future<void> _editLunch(bool saturday, int space) async {
    final period = _lunch[saturday]![space];
    final result = await showDialog<({LunchPeriod? period})>(
      context: context,
      builder: (_) => _LunchDialog(
        space: space, period: period,
        validate: (value) => _lunchError(saturday, space, value),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      final value = result.period;
      if (value == null) {
        _lunch[saturday]!.remove(space);
      } else {
        _lunch[saturday]![space] = value;
      }
    });
  }

  Widget _lunchSection(bool saturday) => Padding(
    key: saturday ? _satLunchKey : _weekLunchKey,
    padding: const EdgeInsets.only(top: 12),
    child: ValueListenableBuilder<TextEditingValue>(
      valueListenable: saturday ? _satCapacity : _weekCapacity,
      builder: (context, value, _) {
        final count = (int.tryParse(value.text.trim()) ?? 0).clamp(0, 65535).toInt();
        final periods = _lunch[saturday]!;
        final extra = periods.keys.where((space) => space > count).toList()..sort();
        final length = count + extra.length;
        if (length == 0) return const SizedBox.shrink();
        return SizedBox(width: 550, child: ExpansionTile(
          initiallyExpanded: widget.lunchBranchId != null &&
              (limaToday().weekday == DateTime.saturday) == saturday,
          title: Text(saturday ? 'Almuerzo · Sábado' : 'Almuerzo · Lunes a viernes'),
          subtitle: const Text('Opcional. Los cupos siguen disponibles.'),
          children: [
            SizedBox(height: 56.0 * length.clamp(1, 4), child: ListView.builder(
              primary: false, itemExtent: 56, itemCount: length,
              itemBuilder: (context, index) {
                final space = index < count ? index + 1 : extra[index - count];
                final period = periods[space];
                return ListTile(
                  dense: true,
                  title: Text('Espacio $space'),
                  subtitle: Text(period == null ? 'Sin configurar' : '${period.start}–${period.end}${space > count ? ' · Fuera de capacidad' : ''}'),
                  trailing: IconButton(
                    tooltip: 'Configurar almuerzo del espacio $space',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: _busy || !_scheduleLoaded ? null : () => _editLunch(saturday, space),
                  ),
                );
              },
            )),
          ],
        ));
      },
    ),
  );

  Future<void> _addClosure() async {
    if (_branch == null) return;
    setState(() { _busy = true; _error = null; });
    try {
      await widget.api.addClosure(_branch!.id, plannerDate(_closureDate),
        _closureReason.text.trim().isEmpty ? null : _closureReason.text.trim());
      _closureReason.clear();
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _deleteClosure(Map<String,dynamic> closure) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) =>
      AlertDialog(title: const Text('¿Reabrir esta fecha?'),
        content: Text('${closure['closure_date']} · ${_branch?.name}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Volver')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar cierre')),
        ]));
    if (confirmed != true || _branch == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.deleteClosure(_branch!.id, (closure['id'] as num).toInt());
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Widget _field(TextEditingController c, String label, String? Function(String?) validator) =>
    SizedBox(width: 160, child: TextFormField(controller: c,
      validator: validator, enabled: !_busy, decoration: InputDecoration(labelText: label)));
  Widget _interval(int current, ValueChanged<int?> changed) =>
    SizedBox(width: 160, child: DropdownButtonFormField<int>(
      isExpanded: true,
      initialValue: current, key: ValueKey('$current-${_branch?.id}'),
      decoration: const InputDecoration(labelText: 'Tramo (min)'),
      items: [for (final n in [15,20,30]) DropdownMenuItem(value: n, child: Text('$n minutos'))],
      onChanged: _busy ? null : changed));

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(uiPagePadding), children: [
    SectionTitle('Horarios y cierres', style: Theme.of(context).textTheme.headlineMedium),
    const SizedBox(height: 8),
    const Text('Define el horario de cada sede. Las citas ya registradas se conservan al cambiarlo.'),
    const SizedBox(height: 20),
    if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
      child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
    SizedBox(width: 290, child: DropdownButtonFormField<BranchOption>(
      key: ValueKey(_branch?.id), initialValue: _branch,
      decoration: const InputDecoration(labelText: 'Sede'),
      items: [for (final b in _branches) DropdownMenuItem(value: b, child: Text(b.name))],
      onChanged: _busy ? null : (b) { setState(() { _branch = b; _versions = []; _closures = []; }); _load(); })),
    const SizedBox(height: 16),
    if (_busy) const LinearProgressIndicator(),
    Card(child: Padding(padding: const EdgeInsets.all(20), child: Form(key: _form, child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Horario semanal', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        OutlinedButton.icon(icon: const Icon(Icons.event), label: Text('Vigente desde ${plannerDate(_validFrom)}'),
          onPressed: _busy ? null : () async {
            final chosen = await showDatePicker(context: context, initialDate: _validFrom,
              firstDate: limaToday(), lastDate: limaToday().add(const Duration(days: 365)));
            if (chosen != null) setState(() {
              _validFrom = chosen;
              _prefillSchedule();
            });
          }),
        const SizedBox(height: 18),
        const Text('Lunes a viernes'),
        const SizedBox(height: 10),
        Wrap(spacing: 12, runSpacing: 12, children: [
          _field(_weekOpen,'Apertura',_time), _field(_weekClose,'Cierre',_time),
          _interval(_weekInterval, (n) => setState(() => _weekInterval = n!)),
          _field(_weekCapacity,'Cupos por tramo',_capacity),
        ]),
        _lunchSection(false),
        const SizedBox(height: 20),
        SizedBox(width: 210, child: SwitchListTile(
          contentPadding: EdgeInsets.zero, title: const Text('Sábado abierto'),
          value: _saturdayOpen, onChanged: _busy ? null : (v) => setState(() => _saturdayOpen = v))),
        if (_saturdayOpen) Wrap(spacing: 12, runSpacing: 12, children: [
          _field(_satOpen,'Apertura',_time), _field(_satClose,'Cierre',_time),
          _interval(_satInterval, (n) => setState(() => _satInterval = n!)),
          _field(_satCapacity,'Cupos por tramo',_capacity),
        ]),
        const SizedBox(height: 12),
        if (_saturdayOpen) _lunchSection(true),
        const Text('Domingo cerrado'),
        const SizedBox(height: 20),
        FilledButton.icon(onPressed: _busy || _branch == null || !_scheduleLoaded ? null : _save,
          icon: const Icon(Icons.save_outlined), label: const Text('Guardar horario')),
      ],
    )))),
    const SizedBox(height: 16),
    Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Cierres por fecha', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(icon: const Icon(Icons.calendar_today),
            label: Text(plannerDate(_closureDate)), onPressed: _busy ? null : () async {
              final selected = await showDatePicker(context: context, initialDate: _closureDate,
                firstDate: limaToday(), lastDate: limaToday().add(const Duration(days: 365)));
              if (selected != null) setState(() => _closureDate = selected);
            }),
          SizedBox(width: 260, child: TextField(controller: _closureReason,
            maxLength: 240, decoration: const InputDecoration(labelText: 'Motivo opcional'))),
          OutlinedButton.icon(onPressed: _busy || _branch == null ? null : _addClosure,
            icon: const Icon(Icons.block), label: const Text('Cerrar fecha')),
        ]),
        for (final closure in _closures) ListTile(
          title: Text('${closure['closure_date']}'),
          subtitle: Text(closure['reason']?.toString() ?? 'Sin motivo'),
          trailing: IconButton(tooltip: 'Eliminar cierre',
            onPressed: _busy ? null : () => _deleteClosure(closure),
            icon: const Icon(Icons.delete_outline))),
        if (_closures.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No hay cierres próximos.')),
      ],
    ))),
    const SizedBox(height: 16),
    Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Versiones de horario', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        if (_versions.isEmpty) const Text('Esta sede aún no tiene horario configurado.'),
        for (final version in _versions) ListTile(
          title: Text('Desde ${version['valid_from']} ${version['valid_to'] == null ? '' : 'hasta ${version['valid_to']}'}'),
          subtitle: Text('L–V: ${_describe(version, 1)}  ·  Sáb: ${_describe(version, 6)}'),
          isThreeLine: true,
        ),
      ],
    ))),
  ]);

  String _describe(Map<String,dynamic> version, int weekday) {
    final days = (version['days'] as List).cast<Map<String,dynamic>>();
    final selected = days.where((d) => d['weekday'] == weekday);
    if (selected.isEmpty) return 'sin configurar';
    final day = selected.first;
    return day['is_open'] != true ? 'cerrado'
      : '${day['opens_at']?.toString().substring(0,5)}–${day['closes_at']?.toString().substring(0,5)}, ${day['interval_minutes']} min, ${day['capacity_per_interval']} cupos';
  }
}

class _LunchDialog extends StatefulWidget {
  const _LunchDialog({required this.space, required this.period, required this.validate});
  final int space;
  final LunchPeriod? period;
  final String? Function(LunchPeriod) validate;

  @override
  State<_LunchDialog> createState() => _LunchDialogState();
}

class _LunchDialogState extends State<_LunchDialog> {
  late final _start = TextEditingController(text: widget.period?.start);
  late final _end = TextEditingController(text: widget.period?.end);
  String? _error;

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Almuerzo · Espacio ${widget.space}'),
    content: SizedBox(width: 340, child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _start, autofocus: true,
        decoration: const InputDecoration(labelText: 'Inicio', hintText: 'HH:MM')),
      const SizedBox(height: 12),
      TextField(controller: _end,
        decoration: const InputDecoration(labelText: 'Fin', hintText: 'HH:MM')),
      if (_error != null) Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
    ])),
    actions: [
      if (widget.period != null)
        TextButton(onPressed: () => Navigator.pop(context, (period: null)), child: const Text('Quitar almuerzo')),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Volver')),
      FilledButton(onPressed: () {
        final period = (start: _start.text.trim(), end: _end.text.trim());
        final error = widget.validate(period);
        if (error != null) {
          setState(() => _error = error);
        } else {
          Navigator.pop(context, (period: period));
        }
      }, child: const Text('Aceptar')),
    ],
  );
}
