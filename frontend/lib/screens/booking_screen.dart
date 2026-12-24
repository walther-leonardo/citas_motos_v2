import 'dart:async';

import 'package:flutter/material.dart';

import '../api/citas_api.dart';
import 'appointment_search_dialog.dart';

class BookingScreen extends StatefulWidget {
  const BookingScreen({
    required this.api,
    required this.user,
    required this.onLogout,
    this.initialBranchId,
    this.initialDate,
    this.initialTime,
    this.closeOnCreated = false,
    super.key,
  });

  final CitasApi api;
  final ApiUser user;
  final Future<void> Function() onLogout;
  final int? initialBranchId;
  final DateTime? initialDate;
  final String? initialTime;
  final bool closeOnCreated;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _plate = TextEditingController();
  final _name = TextEditingController();
  final _document = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _model = TextEditingController();
  final _vehicleType = TextEditingController();
  final _comments = TextEditingController();

  List<BranchOption> _branches = [];
  List<ServiceOption> _level1 = [], _level2 = [], _level3 = [];
  BranchOption? _branch;
  BookingOptions? _bookingOptions;
  String? _callDirection;
  int? _campaignId;
  ServiceOption? _service1, _service2, _service3;
  DateTime _date = limaToday();
  Availability? _availability;
  AvailabilitySlot? _slot;
  AppointmentHold? _hold;
  Timer? _timer;
  int _secondsLeft = 0;
  bool _loading = true, _saving = false;
  int _availabilityRequest = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _date = widget.initialDate ?? limaToday();
    _loadInitial();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _releaseHold();
    for (final c in [
      _plate,
      _name,
      _document,
      _phone,
      _email,
      _model,
      _vehicleType,
      _comments
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final result = await Future.wait([
        widget.api.getBranches(),
        widget.api.getServiceLevel1(),
        widget.api.getBookingOptions(),
      ]);
      _branches = result[0] as List<BranchOption>;
      _level1 = result[1] as List<ServiceOption>;
      _bookingOptions = result[2] as BookingOptions;
      if (_branches.isNotEmpty) {
        _branch = _branches.firstWhere(
          (b) => b.id == widget.initialBranchId,
          orElse: () => _branches.first,
        );
      }
      await _loadAvailability();
      if (mounted && widget.initialTime != null && _availability != null) {
        final matches = _availability!.slots.where(
          (s) =>
              s.startTime.substring(0, 5) == widget.initialTime && s.available,
        );
        if (matches.isNotEmpty) await _selectSlot(matches.first);
      }
    } catch (e) {
      _error = _message(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadAvailability() async {
    if (_branch == null) return;
    final request = ++_availabilityRequest;
    final branchId = _branch!.id;
    final date = _date;
    try {
      final result = await widget.api.getAvailability(branchId, date);
      if (!mounted || request != _availabilityRequest) return;
      setState(() {
        _availability = result;
      });
    } catch (e) {
      if (mounted && request == _availabilityRequest)
        setState(() => _error = _message(e));
    }
  }

  Future<void> _selectDate(DateTime date) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    await _releaseHold();
    if (!mounted) return;
    setState(() {
      _date = DateUtils.dateOnly(date);
      _slot = null;
      _availability = null;
    });
    await _loadAvailability();
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _selectBranch(BranchOption? branch) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    await _releaseHold();
    if (!mounted) return;
    setState(() {
      _branch = branch;
      _slot = null;
      _availability = null;
    });
    await _loadAvailability();
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _selectSlot(AvailabilitySlot slot) async {
    if (_saving || _branch == null || !slot.available) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _releaseHold();
      final hold = await widget.api.createHold(
        branchId: _branch!.id,
        date: _date,
        time: slot.startTime,
      );
      if (!mounted) {
        await widget.api.releaseHold(hold.id);
        return;
      }
      setState(() {
        _hold = hold;
        _slot = slot;
        _secondsLeft = 300;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) return;
        if (_secondsLeft <= 1) {
          timer.cancel();
          _releaseHold();
          setState(() {
            _secondsLeft = 0;
            _slot = null;
            _error = 'La reserva temporal venció. Elige nuevamente el horario.';
          });
          _loadAvailability();
        } else {
          setState(() => _secondsLeft--);
        }
      });
      await _loadAvailability();
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
      await _loadAvailability();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _releaseHold() async {
    _timer?.cancel();
    final hold = _hold;
    _hold = null;
    _slot = null;
    _secondsLeft = 0;
    if (hold != null) {
      try {
        await widget.api.releaseHold(hold.id);
      } catch (_) {}
    }
  }

  Future<void> _loadLevel2(ServiceOption? item) async {
    setState(() {
      _service1 = item;
      _service2 = null;
      _service3 = null;
      _level2 = [];
      _level3 = [];
    });
    if (item == null) return;
    try {
      final values = await widget.api.getServiceLevel2(item.id);
      if (mounted && _service1?.id == item.id) setState(() => _level2 = values);
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    }
  }

  Future<void> _loadLevel3(ServiceOption? item) async {
    setState(() {
      _service2 = item;
      _service3 = null;
      _level3 = [];
    });
    if (item == null) return;
    try {
      final values = await widget.api.getServiceLevel3(item.id);
      if (mounted && _service2?.id == item.id) setState(() => _level3 = values);
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() ||
        _hold == null ||
        _service1 == null ||
        _service2 == null ||
        _service3 == null) {
      setState(() => _error =
          'Selecciona un horario y completa los tres niveles del servicio.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final created = await widget.api.createAppointment({
        'hold_id': _hold!.id,
        'plate': _plate.text.trim().toUpperCase(),
        'customer_name': _name.text.trim(),
        'document_number':
            _document.text.trim().isEmpty ? null : _document.text.trim(),
        'phone': _phone.text.trim(),
        'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
        'vehicle_model': _model.text.trim().isEmpty ? null : _model.text.trim(),
        'vehicle_type':
            _vehicleType.text.trim().isEmpty ? null : _vehicleType.text.trim(),
        'service_level_1_id': _service1!.id,
        'service_level_2_id': _service2!.id,
        'service_level_3_id': _service3!.id,
        'call_direction': _callDirection,
        'campaign_id': _campaignId,
        'comments':
            _comments.text.trim().isEmpty ? null : _comments.text.trim(),
      });
      await _releaseHold();
      if (!mounted) return;
      if (widget.closeOnCreated) {
        Navigator.of(context).pop(created.id);
        return;
      }
      _formKey.currentState!.reset();
      for (final c in [
        _plate,
        _name,
        _document,
        _phone,
        _email,
        _model,
        _vehicleType,
        _comments
      ]) {
        c.clear();
      }
      setState(() {
        _callDirection = null;
        _campaignId = null;
        _service1 = null;
        _service2 = null;
        _service3 = null;
        _level2 = [];
        _level3 = [];
        _slot = null;
      });
      await _loadAvailability();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Cita ${created.id} agendada para ${created.scheduledDate} a las ${created.scheduledTime}.')));
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
      await _loadAvailability();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _reuseCustomerDetails() async {
    if (_saving) return;
    final previous = await showDialog<PlannerAppointment>(
      context: context,
      builder: (_) => AppointmentSearchDialog(
        api: widget.api,
        selectLabel: 'Usar datos en nueva cita',
      ),
    );
    if (!mounted || previous == null) return;
    _plate.text = previous.plate;
    _name.text = previous.text('customer_name');
    _document.text = previous.text('document_number');
    _phone.text = previous.text('phone');
    _email.text = previous.text('email');
    _model.text = previous.text('vehicle_model');
    _vehicleType.text = previous.text('vehicle_type');
    _formKey.currentState?.validate();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Datos cargados. Confirma y corrige lo necesario antes de agendar.'),
    ));
  }

  String _message(Object e) =>
      e is ApiException ? e.message : 'Ocurrió un error inesperado.';
  String _dateText(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  String _timeText(String s) => s.substring(0, 5);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Citas Motos'),
        actions: [
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(child: Text(widget.user.displayName))),
          if (!widget.closeOnCreated)
            IconButton(
                tooltip: 'Cerrar sesión',
                onPressed: _saving ? null : widget.onLogout,
                icon: const Icon(Icons.logout)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text('Nueva cita',
                        style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 4),
                    const Text(
                        'Selecciona sede, fecha y horario; el espacio queda reservado por cinco minutos.'),
                    const SizedBox(height: 20),
                    if (_error != null) _ErrorBox(text: _error!),
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('1. Sede y horario',
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 16),
                                DropdownButtonFormField<BranchOption>(
                                  key: ValueKey(_branch?.id),
                                  initialValue: _branch,
                                  decoration:
                                      const InputDecoration(labelText: 'Sede'),
                                  items: _branches
                                      .map((b) => DropdownMenuItem(
                                          value: b, child: Text(b.name)))
                                      .toList(),
                                  onChanged: _saving ? null : _selectBranch,
                                ),
                                const SizedBox(height: 18),
                                Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: List.generate(15, (i) {
                                      final d =
                                          limaToday().add(Duration(days: i));
                                      final sunday =
                                          d.weekday == DateTime.sunday;
                                      return ChoiceChip(
                                        label: Text(
                                            i == 0 ? 'Hoy' : '${_dateText(d)}'),
                                        selected: DateUtils.isSameDay(d, _date),
                                        onSelected: sunday || _saving
                                            ? null
                                            : (_) => _selectDate(d),
                                      );
                                    })),
                                Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      onPressed: _saving
                                          ? null
                                          : () async {
                                              final chosen =
                                                  await showDatePicker(
                                                      context: context,
                                                      initialDate: _date,
                                                      firstDate: limaToday(),
                                                      lastDate: limaToday().add(
                                                          const Duration(
                                                              days: 14)),
                                                      selectableDayPredicate:
                                                          (d) =>
                                                              d.weekday !=
                                                              DateTime.sunday);
                                              if (chosen != null)
                                                await _selectDate(chosen);
                                            },
                                      icon: const Icon(Icons.calendar_month),
                                      label: const Text('Ver calendario'),
                                    )),
                                if (_availability != null) ...[
                                  if (!_availability!.isOpen)
                                    _ErrorBox(
                                        text: _availability!.reason ??
                                            'La sede está cerrada en esta fecha.'),
                                  if (_availability!.isOpen &&
                                      _availability!.slots
                                          .where((s) => s.available)
                                          .isEmpty)
                                    const Text(
                                        'No hay horarios disponibles para esta fecha.'),
                                  Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: _availability!.slots
                                          .where((s) => s.available)
                                          .map((s) => ChoiceChip(
                                                label: Text(
                                                    '${_timeText(s.startTime)} · ${s.availableSpaces} cupo(s)'),
                                                selected: _slot?.startTime ==
                                                    s.startTime,
                                                onSelected: _saving
                                                    ? null
                                                    : (_) => _selectSlot(s),
                                              ))
                                          .toList()),
                                ],
                                if (_hold != null)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: Text(
                                          'Horario reservado · ${(_secondsLeft ~/ 60).toString().padLeft(2, '0')}:${(_secondsLeft % 60).toString().padLeft(2, '0')} restantes',
                                          style: TextStyle(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                              fontWeight: FontWeight.w600))),
                              ],
                            ))),
                    const SizedBox(height: 16),
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('2. Datos de la cita',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge),
                                     const SizedBox(height: 8),
                                     TextButton.icon(
                                       onPressed: _saving ? null : _reuseCustomerDetails,
                                       icon: const Icon(Icons.person_search),
                                       label: const Text('Buscar cliente o cita anterior'),
                                     ),
                                    const SizedBox(height: 16),
                                    LayoutBuilder(builder: (context, box) {
                                      final wide = box.maxWidth > 700;
                                      return Wrap(
                                          spacing: 12,
                                          runSpacing: 12,
                                          children: [
                                            _field(_plate, 'Placa *',
                                                required: true,
                                                width:
                                                    wide ? 330 : box.maxWidth),
                                            _field(
                                                _name, 'Nombre del cliente *',
                                                required: true,
                                                width:
                                                    wide ? 330 : box.maxWidth),
                                            _field(_phone, 'Teléfono *',
                                                required: true,
                                                width:
                                                    wide ? 330 : box.maxWidth),
                                            _field(_document, 'DNI',
                                                width:
                                                    wide ? 330 : box.maxWidth),
                                            _field(_email, 'Correo',
                                                width:
                                                    wide ? 330 : box.maxWidth),
                                            _field(_model, 'Modelo',
                                                width:
                                                    wide ? 330 : box.maxWidth),
                                            _field(_vehicleType,
                                                'Tipo de vehículo',
                                                width:
                                                    wide ? 330 : box.maxWidth),
                                          ]);
                                    }),
                                    const SizedBox(height: 14),
                                    _serviceDropdown(_level1, _service1,
                                        'Nivel 1', _loadLevel2),
                                    const SizedBox(height: 12),
                                    _serviceDropdown(_level2, _service2,
                                        'Nivel 2', _loadLevel3),
                                    const SizedBox(height: 12),
                                    _serviceDropdown(
                                        _level3, _service3, 'Nivel 3',
                                        (v) async {
                                      setState(() => _service3 = v);
                                    }),
                                    const SizedBox(height: 12),
                                    DropdownButtonFormField<String>(
                                     key: ValueKey('origin-$_callDirection'),
                                     initialValue: _callDirection,
                                     isExpanded: true,
                                     decoration: InputDecoration(
                                       labelText: 'Origen de llamada${_bookingOptions?.requireCallDirection == true ? ' *' : ' (opcional)'}',
                                     ),
                                     items: const [
                                       DropdownMenuItem<String>(value: null, child: Text('Sin indicar')),
                                       DropdownMenuItem(value: 'inbound', child: Text('Entrante · llamó el cliente')),
                                       DropdownMenuItem(value: 'outbound', child: Text('Saliente · llamó la teleoperadora')),
                                     ],
                                     onChanged: _saving ? null : (value) => setState(() => _callDirection = value),
                                     validator: (value) => _bookingOptions?.requireCallDirection == true && value == null
                                         ? 'Selecciona el origen de la llamada.' : null,
                                   ),
                                   const SizedBox(height: 12),
                                   DropdownButtonFormField<int>(
                                     key: ValueKey('campaign-$_campaignId'),
                                     initialValue: _campaignId,
                                     isExpanded: true,
                                     decoration: InputDecoration(
                                       labelText: 'Campaña${_bookingOptions?.requireCampaign == true ? ' *' : ' (opcional)'}',
                                     ),
                                     items: [
                                       const DropdownMenuItem<int>(value: null, child: Text('Sin campaña')),
                                       for (final campaign in _bookingOptions?.campaigns ?? <CampaignOption>[])
                                         DropdownMenuItem(value: campaign.id, child: Text(campaign.name)),
                                     ],
                                     onChanged: _saving ? null : (value) => setState(() => _campaignId = value),
                                     validator: (value) => _bookingOptions?.requireCampaign == true && value == null
                                         ? 'Selecciona una campaña.' : null,
                                   ),
                                   const SizedBox(height: 12),
                                   TextFormField(
                                        controller: _comments,
                                        minLines: 2,
                                        maxLines: 4,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'Comentarios (opcional)')),
                                    const SizedBox(height: 20),
                                    SizedBox(
                                        width: double.infinity,
                                        child: FilledButton.icon(
                                          onPressed: _saving ? null : _submit,
                                          icon: _saving
                                              ? const SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2))
                                              : const Icon(
                                                  Icons.event_available),
                                          label: Text(_saving
                                              ? 'Procesando.'
                                              : 'Confirmar cita'),
                                        )),
                                  ],
                                )))),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _field(TextEditingController c, String label,
          {bool required = false, double? width}) =>
      SizedBox(
          width: width,
          child: TextFormField(
            controller: c,
            textCapitalization: label == 'Placa *'
                ? TextCapitalization.characters
                : TextCapitalization.words,
            decoration: InputDecoration(labelText: label),
            validator: required
                ? (v) =>
                    v == null || v.trim().isEmpty ? 'Campo obligatorio.' : null
                : null,
          ));

  Widget _serviceDropdown(List<ServiceOption> list, ServiceOption? value,
          String label, ValueChanged<ServiceOption?> onChanged) =>
      DropdownButtonFormField<ServiceOption>(
        key: ValueKey('$label-${value?.id}'),
        initialValue: value,
        decoration: InputDecoration(labelText: '$label *'),
        items: list
            .map((s) => DropdownMenuItem(value: s, child: Text(s.name)))
            .toList(),
        onChanged: onChanged,
        validator: (v) => v == null ? 'Selecciona una opción.' : null,
      );
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(10)),
        child: Text(text,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer)),
      );
}

