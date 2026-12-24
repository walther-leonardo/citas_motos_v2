import 'package:flutter/material.dart';
import '../api/citas_api.dart';

class ScheduleAdminScreen extends StatefulWidget {
  const ScheduleAdminScreen({required this.api, super.key});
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
      setState(() { _branches = branches; _branch = branches.isEmpty ? null : branches.first; });
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
  }

  Future<void> _load() async {
    final branch = _branch;
    if (branch == null) return;
    setState(() { _busy = true; _error = null; });
    try {
      final versions = await widget.api.getSchedules(branch.id);
      final closures = await widget.api.getClosures(branch.id);
      if (!mounted || _branch?.id != branch.id) return;
      setState(() {
        _versions = versions;
        _closures = closures;
        _prefillSchedule();
      });
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  void _prefillSchedule() {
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
        'weekdays': _day(true,_weekOpen,_weekClose,_weekInterval,_weekCapacity),
        'saturday': _day(_saturdayOpen,_satOpen,_satClose,_satInterval,_satCapacity),
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Horario guardado. Actualiza el planner para verlo.')));
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }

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
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(20), children: [
    Text('Horarios y cierres', style: Theme.of(context).textTheme.headlineMedium),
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
        const SizedBox(height: 20),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Sábado abierto'),
          value: _saturdayOpen, onChanged: _busy ? null : (v) => setState(() => _saturdayOpen = v)),
        if (_saturdayOpen) Wrap(spacing: 12, runSpacing: 12, children: [
          _field(_satOpen,'Apertura',_time), _field(_satClose,'Cierre',_time),
          _interval(_satInterval, (n) => setState(() => _satInterval = n!)),
          _field(_satCapacity,'Cupos por tramo',_capacity),
        ]),
        const SizedBox(height: 12),
        const Text('Domingo cerrado'),
        const SizedBox(height: 20),
        FilledButton.icon(onPressed: _busy || _branch == null ? null : _save,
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
