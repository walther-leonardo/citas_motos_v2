import 'package:flutter/material.dart';
import '../citas_theme.dart';

import '../api/citas_api.dart';

class ExportScreen extends StatefulWidget {
  const ExportScreen({required this.api, super.key});
  final CitasApi api;

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  List<BranchOption> _branches = [];
  int? _branchId;
  String? _status, _error;
  DateTime? _createdFrom, _createdTo, _scheduledFrom, _scheduledTo;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadBranches();
  }

  Future<void> _loadBranches() async {
    try {
      final branches = await widget.api.getBranches();
      if (mounted) setState(() => _branches = branches);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _chooseDate(DateTime? current, ValueChanged<DateTime?> save) async {
    final now = limaToday();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(2000),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => save(picked));
  }

  Widget _dateField(String label, DateTime? value, ValueChanged<DateTime?> save) =>
      SizedBox(width: 210, child: OutlinedButton.icon(
        onPressed: _busy ? null : () => _chooseDate(value, save),
        icon: const Icon(Icons.calendar_month_outlined),
        label: Text('$label: ${value == null ? 'Todas' : plannerDate(value)}'),
      ));

  Future<void> _download() async {
    if (_busy) return;
    if (_createdFrom != null && _createdTo != null && _createdFrom!.isAfter(_createdTo!) ||
        _scheduledFrom != null && _scheduledTo != null && _scheduledFrom!.isAfter(_scheduledTo!)) {
      setState(() => _error = 'La fecha inicial debe ser anterior o igual a la final.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await widget.api.exportAppointments({
        if (_createdFrom != null) 'created_from': plannerDate(_createdFrom!),
        if (_createdTo != null) 'created_to': plannerDate(_createdTo!),
        if (_scheduledFrom != null) 'scheduled_from': plannerDate(_scheduledFrom!),
        if (_scheduledTo != null) 'scheduled_to': plannerDate(_scheduledTo!),
        if (_branchId != null) 'branch_id': '$_branchId',
        if (_status != null) 'status': _status!,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Descarga iniciada. Revisa la carpeta de descargas.')));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(uiPagePadding),
    children: [
      SectionTitle('Exportar citas', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      const Text('Las fechas de creación y de cita se filtran por separado. Sin filtros se exporta todo el historial, incluidas las canceladas y reprogramadas.'),
      const SizedBox(height: 20),
      Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Fecha de creación', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 8, children: [
            _dateField('Desde', _createdFrom, (v) => _createdFrom = v),
            _dateField('Hasta', _createdTo, (v) => _createdTo = v),
          ]),
          const SizedBox(height: 16),
          Text('Fecha agendada', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 8, children: [
            _dateField('Desde', _scheduledFrom, (v) => _scheduledFrom = v),
            _dateField('Hasta', _scheduledTo, (v) => _scheduledTo = v),
          ]),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, children: [
            SizedBox(width: 250, child: DropdownButtonFormField<int?>(
              key: ValueKey('branch-$_branchId'),
              initialValue: _branchId,
              decoration: const InputDecoration(labelText: 'Sede'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Todas')),
                for (final branch in _branches)
                  DropdownMenuItem<int?>(value: branch.id, child: Text(branch.name)),
              ],
              onChanged: _busy ? null : (v) => setState(() => _branchId = v),
            )),
            SizedBox(width: 250, child: DropdownButtonFormField<String?>(
              key: ValueKey('status-$_status'),
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Estado'),
              items: const [
                DropdownMenuItem<String?>(value: null, child: Text('Todos')),
                DropdownMenuItem(value: 'scheduled', child: Text('Agendada')),
                DropdownMenuItem(value: 'cancelled', child: Text('Cancelada')),
                DropdownMenuItem(value: 'rescheduled', child: Text('Reprogramada')),
              ],
              onChanged: _busy ? null : (v) => setState(() => _status = v),
            )),
          ]),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: _busy ? null : () => setState(() {
              _createdFrom = _createdTo = _scheduledFrom = _scheduledTo = null;
              _branchId = null;
              _status = null;
              _error = null;
            }),
            icon: const Icon(Icons.filter_alt_off_outlined),
            label: const Text('Limpiar filtros'),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.all(8),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _download,
            icon: const Icon(Icons.download_outlined),
            label: Text(_busy ? 'Preparando Excel…' : 'Descargar Excel'),
          ),
        ],
      ))),
    ],
  );
}

