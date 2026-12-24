import 'package:flutter/material.dart';

import '../api/citas_api.dart';

class AppointmentEditDialog extends StatefulWidget {
  const AppointmentEditDialog(
      {required this.api, required this.appointment, super.key});
  final CitasApi api;
  final PlannerAppointment appointment;

  @override
  State<AppointmentEditDialog> createState() => _AppointmentEditDialogState();
}

class _AppointmentEditDialogState extends State<AppointmentEditDialog> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _fields;
  List<ServiceOption> _one = [], _two = [], _three = [];
  ServiceOption? _first, _second, _third;
  bool _replaceService = false, _busy = false, _catalogBusy = false;
  String? _error;
  BookingOptions? _options;
  String? _direction;
  int? _campaignId;
  bool _directionChanged = false, _campaignChanged = false;
  static const _labels = {
    'plate': 'Placa *',
    'customer_name': 'Nombre *',
    'phone': 'Teléfono *',
    'document_number': 'DNI',
    'email': 'Correo',
    'vehicle_model': 'Modelo',
    'vehicle_type': 'Tipo de vehículo',
    'comments': 'Comentarios',
  };
  static const _limits = {
    'plate': 24,
    'customer_name': 180,
    'phone': 40,
    'document_number': 24,
    'email': 254,
    'vehicle_model': 120,
    'vehicle_type': 80,
  };

  @override
  void initState() {
    super.initState();
    _direction = widget.appointment.values['call_direction'] as String?;
    _campaignId = (widget.appointment.values['campaign_id'] as num?)?.toInt();
    _loadBookingOptions();
    _fields = {
      for (final key in _labels.keys)
        key: TextEditingController(text: widget.appointment.text(key))
    };
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadBookingOptions() async {
    try {
      final options = await widget.api.getBookingOptions();
      if (mounted) setState(() => _options = options);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _catalogBusy = true;
      _error = null;
    });
    try {
      final items = await widget.api.getServiceLevel1();
      if (mounted) setState(() => _one = items);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _catalogBusy = false);
    }
  }

  Future<void> _changeFirst(ServiceOption? item) async {
    setState(() {
      _first = item;
      _second = null;
      _third = null;
      _two = [];
      _three = [];
      _catalogBusy = true;
    });
    try {
      final items = item == null
          ? <ServiceOption>[]
          : await widget.api.getServiceLevel2(item.id);
      if (mounted) setState(() => _two = items);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _catalogBusy = false);
    }
  }

  Future<void> _changeSecond(ServiceOption? item) async {
    setState(() {
      _second = item;
      _third = null;
      _three = [];
      _catalogBusy = true;
    });
    try {
      final items = item == null
          ? <ServiceOption>[]
          : await widget.api.getServiceLevel3(item.id);
      if (mounted) setState(() => _three = items);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _catalogBusy = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final payload = <String, dynamic>{
        for (final entry in _fields.entries)
          entry.key:
              entry.value.text.trim().isEmpty ? null : entry.value.text.trim(),
      };
      if (_directionChanged) payload['call_direction'] = _direction;
      if (_campaignChanged) payload['campaign_id'] = _campaignId;
      if (_replaceService) {
        payload.addAll({
          'service_level_1_id': _first!.id,
          'service_level_2_id': _second!.id,
          'service_level_3_id': _third!.id,
        });
      }
      await widget.api.updateAppointment(widget.appointment.id, payload);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _select(String label, List<ServiceOption> items, ServiceOption? value,
          ValueChanged<ServiceOption?> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<ServiceOption>(
          key: ValueKey('$label-${value?.id}'),
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final item in items)
              DropdownMenuItem(value: item, child: Text(item.name))
          ],
          onChanged: _busy || _catalogBusy ? null : onChanged,
          validator: (v) =>
              _replaceService && v == null ? 'Selecciona el servicio.' : null,
        ),
      );

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AlertDialog(
          title: Text('Editar cita #${widget.appointment.id}'),
          content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Form(
                    key: _form,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final entry in _fields.entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: TextFormField(
                              controller: entry.value,
                              enabled: !_busy,
                              maxLength: _limits[entry.key],
                              minLines: entry.key == 'comments' ? 2 : 1,
                              maxLines: entry.key == 'comments' ? 4 : 1,
                              decoration: InputDecoration(
                                  labelText: _labels[entry.key],
                                  counterText: ''),
                              validator: (v) {
                                if (['plate', 'customer_name', 'phone']
                                        .contains(entry.key) &&
                                    (v == null || v.trim().isEmpty))
                                  return 'Campo obligatorio.';
                                return null;
                              },
                            ),
                          ),
                        if (_options != null) ...[
                          DropdownButtonFormField<String>(
                            key: ValueKey('edit-direction-$_direction'),
                            initialValue: _direction,
                            decoration: InputDecoration(labelText:
                              'Origen de llamada${_options!.requireCallDirection ? ' *' : ' (opcional)'}'),
                            items: const [
                              DropdownMenuItem<String>(value: null, child: Text('Sin indicar')),
                              DropdownMenuItem(value: 'inbound', child: Text('Entrante · llamó el cliente')),
                              DropdownMenuItem(value: 'outbound', child: Text('Saliente · llamó la teleoperadora')),
                            ],
                            onChanged: _busy ? null : (v) => setState(() {
                              _direction = v;
                              _directionChanged = true;
                            }),
                            validator: (v) => _options!.requireCallDirection && v == null
                                ? 'Selecciona el origen de la llamada.' : null,
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            key: ValueKey('edit-campaign-$_campaignId'),
                            initialValue: _campaignId,
                            isExpanded: true,
                            decoration: InputDecoration(labelText:
                              'Campaña${_options!.requireCampaign ? ' *' : ' (opcional)'}'),
                            items: [
                              const DropdownMenuItem<int>(value: null, child: Text('Sin campaña')),
                              if (_campaignId != null && !_options!.campaigns.any((c) => c.id == _campaignId))
                                DropdownMenuItem<int>(
                                  value: _campaignId,
                                  child: Text('${widget.appointment.text('campaign_snapshot')} (inactiva)'),
                                ),
                              for (final campaign in _options!.campaigns)
                                DropdownMenuItem(value: campaign.id, child: Text(campaign.name)),
                            ],
                            onChanged: _busy ? null : (v) => setState(() {
                              _campaignId = v;
                              _campaignChanged = true;
                            }),
                            validator: (v) => _options!.requireCampaign && v == null
                                ? 'Selecciona una campaña.' : null,
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text('Servicio actual: ${[
                          for (var i = 1; i <= 3; i++)
                            widget.appointment
                                .text('service_level_${i}_snapshot')
                        ].join(' → ')}'),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Cambiar servicio'),
                          value: _replaceService,
                          onChanged: _busy || _catalogBusy
                              ? null
                              : (v) {
                                  setState(() => _replaceService = v ?? false);
                                  if (_replaceService && _one.isEmpty)
                                    _loadCatalog();
                                },
                        ),
                        if (_catalogBusy) const LinearProgressIndicator(),
                        if (_replaceService) ...[
                          _select('Nivel 1', _one, _first, _changeFirst),
                          _select('Nivel 2', _two, _second, _changeSecond),
                          _select('Nivel 3', _three, _third,
                              (v) => setState(() => _third = v)),
                        ],
                        if (_error != null)
                          Text(_error!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error)),
                      ],
                    )),
              )),
          actions: [
            TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Volver')),
            FilledButton(
                onPressed: _busy || _catalogBusy ? null : _save,
                child: Text(_busy ? 'Guardando…' : 'Guardar cambios')),
          ],
        ),
      );
}
