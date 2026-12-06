import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/citas_api.dart';
import 'appointment_edit_dialog.dart';
import 'appointment_search_dialog.dart';
import 'booking_screen.dart';

class PlannerScreen extends StatefulWidget {
  const PlannerScreen(
      {required this.api,
      required this.user,
      required this.onLogout,
      super.key});
  final CitasApi api;
  final ApiUser user;
  final Future<void> Function() onLogout;

  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends State<PlannerScreen> {
  static const _branchOrder = <String, int>{
    'SUR': 0,
    'SM': 1,
    'SM_MML': 2,
    'PAN': 3,
  };

  // Google-inspired colors: identify the active sede without changing appointment status colors.
  Color get _branchColor => switch (_branch?.code.toUpperCase()) {
        'SUR' => const Color(0xFF1A73E8),
        'SM' => const Color(0xFF188038),
        'SM_MML' => const Color(0xFFF9AB00),
        'PAN' => const Color(0xFF00897B),
        _ => const Color(0xFFB3261E),
      };

  Color get _branchOnColor =>
      _branch?.code.toUpperCase() == 'SM_MML' ? Colors.black87 : Colors.white;

  List<BranchOption> _branches = [];
  BranchOption? _branch;
  PlannerData? _data;
  bool _loading = true, _busy = false, _dialogOpen = false;
  String? _error;
  int _request = 0;
  final _headX = ScrollController(), _bodyX = ScrollController();
  final _timesY = ScrollController(), _bodyY = ScrollController();
  bool _syncing = false;
  final _gridKey = GlobalKey();
  Timer? _dragScroll;
  Offset? _dragPosition;

  void _startDragScroll() {
    _dragScroll?.cancel();
    _dragScroll = Timer.periodic(const Duration(milliseconds: 60), (_) {
      final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
      final pointer = _dragPosition;
      if (box == null || pointer == null) return;
      final point = box.globalToLocal(pointer);
      if (point.dx < 0 ||
          point.dy < 0 ||
          point.dx > box.size.width ||
          point.dy > box.size.height) return;
      void advance(ScrollController controller, double delta) {
        if (!controller.hasClients || delta == 0) return;
        controller.jumpTo((controller.offset + delta)
            .clamp(0.0, controller.position.maxScrollExtent));
      }

      advance(
          _bodyX,
          point.dx > box.size.width - 48
              ? 22
              : point.dx < 110
                  ? -22
                  : 0);
      advance(
          _bodyY,
          point.dy > box.size.height - 48
              ? 18
              : point.dy < 110
                  ? -18
                  : 0);
    });
  }

  void _stopDragScroll() {
    _dragScroll?.cancel();
    _dragPosition = null;
  }

  @override
  void initState() {
    super.initState();
    _headX.addListener(() => _sync(_headX, _bodyX));
    _bodyX.addListener(() => _sync(_bodyX, _headX));
    _timesY.addListener(() => _sync(_timesY, _bodyY));
    _bodyY.addListener(() => _sync(_bodyY, _timesY));
    _initialize();
  }

  void _sync(ScrollController source, ScrollController target) {
    if (_syncing || !source.hasClients || !target.hasClients) return;
    _syncing = true;
    target.jumpTo(source.offset.clamp(0.0, target.position.maxScrollExtent));
    _syncing = false;
  }

  @override
  void dispose() {
    _stopDragScroll();
    for (final c in [_headX, _bodyX, _timesY, _bodyY]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      final branches = await widget.api.getBranches();
      if (!mounted) return;
      setState(() {
        _branches = [...branches]
          ..sort((a, b) {
            final rank = (_branchOrder[a.code.toUpperCase()] ?? 100)
                .compareTo(_branchOrder[b.code.toUpperCase()] ?? 100);
            return rank != 0 ? rank : a.name.compareTo(b.name);
          });
        _branch = _branches.isEmpty ? null : _branches.first;
      });
      await _refresh();
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString();
          _loading = false;
        });
    }
  }

  Future<void> _refresh() async {
    final branch = _branch;
    if (branch == null) {
      setState(() {
        _loading = false;
        _error = 'No hay sedes activas.';
      });
      return;
    }
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.getPlanner(branch.id);
      if (mounted && request == _request) setState(() => _data = result);
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = e.toString());
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  void _notice(String message) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _book({DateTime? date, String? time}) async {
    if (_busy || _dialogOpen || _loading || _branch == null) return;
    _dialogOpen = true;
    try {
      final id = await Navigator.of(context).push<int>(MaterialPageRoute(
        builder: (_) => BookingScreen(
            api: widget.api,
            user: widget.user,
            onLogout: widget.onLogout,
            initialBranchId: _branch!.id,
            initialDate: date,
            initialTime: time,
            closeOnCreated: true),
      ));
      if (id != null) _notice('Cita #$id registrada.');
    } finally {
      _dialogOpen = false;
      if (mounted) await _refresh();
    }
  }

  Future<void> _searchAppointments() async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      final appointment = await showDialog<PlannerAppointment>(
        context: context,
        builder: (_) => AppointmentSearchDialog(api: widget.api),
      );
      if (!mounted || appointment == null) return;
      _dialogOpen = false;
      await _details(appointment);
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _details(PlannerAppointment appointment) async {
    if (_busy || _dialogOpen || _loading) return;
    _dialogOpen = true;
    final action = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('${appointment.plate} · Cita #${appointment.id}'),
              content: SizedBox(
                  width: 500,
                  child: SingleChildScrollView(
                      child: SelectableText(appointment.summary))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cerrar')),
                if (appointment.text('status') == 'scheduled') TextButton.icon(
                    onPressed: () => Navigator.pop(context, 'cancel'),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Cancelar cita')),
                if (appointment.text('status') == 'scheduled') OutlinedButton(
                    onPressed: () => Navigator.pop(context, 'move'),
                    child: const Text('Reprogramar')),
                if (appointment.text('status') == 'scheduled') FilledButton(
                    onPressed: () => Navigator.pop(context, 'edit'),
                    child: const Text('Editar datos')),
              ],
            ));
    _dialogOpen = false;
    if (!mounted) return;
    if (action == 'cancel') await _cancel(appointment);
    if (action == 'move') await _chooseDestination(appointment);
    if (action == 'edit') {
      _dialogOpen = true;
      final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            AppointmentEditDialog(api: widget.api, appointment: appointment),
      );
      _dialogOpen = false;
      if (saved == true) _notice('Cita #${appointment.id} actualizada.');
      if (mounted) await _refresh();
    }
  }

  Future<void> _cancel(PlannerAppointment appointment) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('¿Cancelar cita #${appointment.id}?'),
              content: SizedBox(
                  width: 420,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(
                        '${appointment.plate} · ${appointment.date} · ${appointment.time}\nSe liberará el cupo y la cita quedará en el historial.'),
                    const SizedBox(height: 16),
                    TextField(
                        controller: reason,
                        maxLength: 500,
                        decoration: const InputDecoration(
                            labelText: 'Motivo (opcional)')),
                  ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Volver')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Cancelar cita')),
              ],
            ));
    final text = reason.text.trim();
    // Controllers stay alive until the dialog exit animation has finished.
    Future<void>.delayed(const Duration(seconds: 1), reason.dispose);
    _dialogOpen = false;
    if (accepted != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api
          .cancelAppointment(appointment.id, text.isEmpty ? null : text);
      _notice('Cita cancelada. Cupo liberado.');
    } catch (e) {
      _notice(e.toString());
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _refresh();
      }
    }
  }

  Future<void> _chooseDestination(PlannerAppointment appointment) async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    final target = await showDialog<_Destination>(
        context: context,
        builder: (_) => _DestinationDialog(
            api: widget.api, branches: _branches, appointment: appointment));
    _dialogOpen = false;
    if (target != null && mounted) {
      await _move(appointment, target.branch, target.date, target.time);
    }
  }

  Future<void> _move(PlannerAppointment appointment, BranchOption branch,
      DateTime date, String time) async {
    if (_busy || _dialogOpen || _loading) return;
    if (appointment.branchId == branch.id &&
        appointment.date == plannerDate(date) &&
        appointment.time == time) return;
    _dialogOpen = true;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('Reprogramar ${appointment.plate}'),
              content: Text(
                  'De ${appointment.date} ${appointment.time}\na ${branch.name} · ${plannerDate(date)} $time.\n\nSe creará una nueva cita vinculada a la anterior.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Volver')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Confirmar cambio')),
              ],
            ));
    _dialogOpen = false;
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    AppointmentHold? hold;
    try {
      hold = await widget.api
          .createHold(branchId: branch.id, date: date, time: '$time:00');
      final created =
          await widget.api.rescheduleAppointment(appointment.id, hold.id);
      _notice('Cita #${appointment.id} reprogramada como #${created.id}.');
    } catch (e) {
      _notice('No se pudo mover la cita. ${e.toString()}');
    } finally {
      if (hold != null) {
        try {
          await widget.api.releaseHold(hold.id);
        } catch (_) {}
      }
      if (mounted) {
        setState(() => _busy = false);
        await _refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _branchColor;
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(context).colorScheme.copyWith(
          primary: accent,
          onPrimary: _branchOnColor,
        ),
      ),
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: accent,
          foregroundColor: _branchOnColor,
          title: Text('Planner · ${_branch?.name ?? 'Citas Motos'}'),
          actions: [
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(child: Text(widget.user.displayName))),
            IconButton(
                tooltip: 'Cerrar sesión',
                onPressed: _busy || _dialogOpen ? null : widget.onLogout,
                icon: const Icon(Icons.logout)),
          ],
        ),
        body: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Wrap(
                spacing: 14,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                      width: 210,
                      child: DropdownButtonFormField<BranchOption>(
                        key: ValueKey(_branch?.id),
                        initialValue: _branch,
                        decoration: InputDecoration(
                            labelText: 'Sede',
                            isDense: true,
                            filled: true,
                            fillColor: Color.alphaBlend(
                                accent.withValues(alpha: 0.12), Colors.white),
                            enabledBorder: OutlineInputBorder(
                                borderSide: BorderSide(color: accent, width: 2)),
                            focusedBorder: OutlineInputBorder(
                                borderSide: BorderSide(color: accent, width: 2))),
                        items: [
                          for (final b in _branches)
                            DropdownMenuItem(value: b, child: Text(b.name))
                        ],
                        onChanged: _busy || _dialogOpen
                            ? null
                            : (b) {
                                setState(() {
                                  _branch = b;
                                  _data = null;
                                });
                                _refresh();
                              },
                      )),
                  FilledButton.icon(
                      onPressed: _loading || _busy ? null : () => _book(),
                      icon: const Icon(Icons.add),
                      label: const Text('Nueva cita')),
                  OutlinedButton.icon(
                      onPressed: _busy || _dialogOpen ? null : _searchAppointments,
                      icon: const Icon(Icons.search),
                      label: const Text('Buscar citas')),
                  OutlinedButton.icon(
                      onPressed: _loading || _busy ? null : _refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Actualizar')),
                  _trash(),
                  const Text(
                      'Verde: cita · Ámbar: reserva temporal · Blanco: libre',
                      style: TextStyle(fontSize: 12)),
                ],
              )),
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Doble clic: agendar o abrir cita. Arrastra una placa a un espacio libre o al tacho.',
                    style: TextStyle(fontSize: 12),
                  ))),
          if (_loading || _busy) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            MaterialBanner(
              content: Text(_error!),
              actions: [
                TextButton(
                    onPressed: _initialize, child: const Text('Reintentar'))
              ],
            ),
          Expanded(
              child: _data == null
                  ? Center(
                      child: Text(_loading
                          ? 'Cargando planner.'
                          : 'No se pudo cargar el planner.'))
                  : AbsorbPointer(
                      absorbing: _loading || _busy, child: _grid())),
        ]),
      ),
    );
  }

  Widget _trash() => DragTarget<PlannerAppointment>(
        onWillAcceptWithDetails: (_) => !_busy && !_dialogOpen && !_loading,
        onAcceptWithDetails: (details) => _cancel(details.data),
        builder: (context, candidates, rejected) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            border: Border.all(
                color: candidates.isEmpty ? Colors.grey.shade400 : Colors.red),
            color: candidates.isEmpty ? Colors.white : Colors.red.shade100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.delete_outline, color: Colors.red),
            SizedBox(width: 6),
            Text('Arrastra para cancelar'),
          ]),
        ),
      );

  Widget _grid() {
    final days = _data!.days;
    final times = {
      for (final d in days)
        for (final s in d.slots) s.time
    }.toList()
      ..sort();
    if (times.isEmpty) {
      return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              for (final day in days)
                ListTile(
                  title: Text(plannerDate(day.date)),
                  subtitle: Text(day.reason ?? 'Sin horarios.'),
                )
            ],
          ));
    }
    final rows = [
      for (final d in days) {for (final s in d.slots) s.time: s}
    ];
    final counts = [
      for (final d in days)
        for (final s in d.slots) math.max(s.capacity, s.appointments.length)
    ];
    final columnWidth = math
        .max(184, (counts.isEmpty ? 2 : counts.reduce(math.max)) * 88)
        .toDouble();
    final width = days.length * columnWidth;
    const height = 44.0;
    return Padding(
        key: _gridKey,
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(children: [
            const SizedBox(
                width: 64, height: 72, child: Center(child: Text('Hora'))),
            Expanded(
                child: SingleChildScrollView(
              controller: _headX,
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final d in days)
                  SizedBox(
                    width: columnWidth,
                    height: 72,
                    child: Tooltip(
                      message: d.reason ??
                          'Doble clic en un espacio libre para agendar.',
                      child: Container(
                        decoration: BoxDecoration(
                            color: d.reason != null
                                ? Colors.grey.shade200
                                : Color.alphaBlend(
                                    _branchColor.withValues(alpha: 0.10),
                                    Colors.white),
                            border: const Border(
                                right: BorderSide(color: Colors.white))),
                        padding: const EdgeInsets.all(6),
                        child: Column(children: [
                          Text(
                              '${_weekday(d.date)} ${d.date.day}/${d.date.month}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${d.total} cita(s)',
                              style: const TextStyle(fontSize: 12)),
                          if (d.reason != null)
                            Text(d.reason!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10)),
                        ]),
                      ),
                    ),
                  )
              ]),
            )),
          ]),
          Expanded(
              child: Row(children: [
            SizedBox(
                width: 64,
                child: ListView.builder(
                  controller: _timesY,
                  itemExtent: height,
                  itemCount: times.length,
                  itemBuilder: (_, i) => Center(
                      child:
                          Text(times[i], style: const TextStyle(fontSize: 12))),
                )),
            Expanded(
                child: Scrollbar(
              controller: _bodyX,
              thumbVisibility: true,
              notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
              child: SingleChildScrollView(
                controller: _bodyX,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                    width: width,
                    child: Scrollbar(
                      controller: _bodyY,
                      thumbVisibility: true,
                      notificationPredicate: (n) =>
                          n.metrics.axis == Axis.vertical,
                      child: ListView.builder(
                        controller: _bodyY,
                        itemExtent: height,
                        itemCount: times.length,
                        itemBuilder: (_, i) => Row(children: [
                          for (var day = 0; day < days.length; day++)
                            SizedBox(
                                width: columnWidth,
                                height: height,
                                child:
                                    _slotCell(days[day], rows[day][times[i]])),
                        ]),
                      ),
                    )),
              ),
            )),
          ])),
          const SizedBox(height: 12),
        ]));
  }

  String _weekday(DateTime d) =>
      const ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'][d.weekday - 1];

  Widget _slotCell(PlannerDay day, PlannerSlot? slot) {
    if (slot == null)
      return Container(
        margin: const EdgeInsets.all(1),
        color: Colors.grey.shade200,
        child: Tooltip(
            message: day.reason ?? 'Fuera de horario',
            child: const SizedBox.expand()),
      );
    final cells = <Widget>[
      for (final a in slot.appointments) _appointmentCell(a),
    ];
    // Off-grid bookings consume capacity in their containing interval.
    final unavailable =
        math.max(0, slot.capacity - slot.appointments.length - slot.free);
    for (var i = 0; i < unavailable; i++) {
      cells.add(_tile(i < slot.held ? 'Reserva' : 'Ocupado',
          i < slot.held ? Colors.amber.shade100 : Colors.grey.shade300));
    }
    for (var i = 0; i < slot.free; i++) {
      cells.add(_freeCell(day, slot));
    }
    if (cells.isEmpty) cells.add(_tile('-', Colors.grey.shade200));
    return Row(children: [for (final c in cells) Expanded(child: c)]);
  }

  Widget _tile(String label, Color color) => Container(
        alignment: Alignment.center,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
            color: color,
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(4)),
        child: Text(label,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      );

  Widget _appointmentCell(PlannerAppointment appointment) {
    final tile = Tooltip(
      message: appointment.summary,
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          onDoubleTap: () => _details(appointment),
          child: _tile(appointment.plate, const Color(0xFFC8E6C9)),
        ),
      ),
    );
    return Draggable<PlannerAppointment>(
      data: appointment,
      maxSimultaneousDrags: _busy || _dialogOpen ? 0 : 1,
      onDragStarted: _startDragScroll,
      onDragUpdate: (details) => _dragPosition = details.globalPosition,
      onDragEnd: (_) => _stopDragScroll(),
      feedback: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
              width: 100,
              height: 40,
              child: _tile(appointment.plate, Colors.green.shade100))),
      childWhenDragging: Opacity(opacity: 0.35, child: tile),
      child: tile,
    );
  }

  Widget _freeCell(PlannerDay day, PlannerSlot slot) {
    if (!slot.bookable)
      return Tooltip(
          message: 'Horario pasado.', child: _tile('-', Colors.grey.shade100));
    return DragTarget<PlannerAppointment>(
      onWillAcceptWithDetails: (details) =>
          !_busy &&
          !_dialogOpen &&
          !(details.data.date == plannerDate(day.date) &&
              details.data.time == slot.time),
      onAcceptWithDetails: (details) =>
          _move(details.data, _branch!, day.date, slot.time),
      builder: (context, candidates, rejected) => Tooltip(
        message:
            'Doble clic para agendar · ${plannerDate(day.date)} ${slot.time}',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onDoubleTap: () => _book(date: day.date, time: slot.time),
            child: _tile(candidates.isEmpty ? '+' : 'Mover aquí',
                candidates.isEmpty ? Colors.white : Colors.blue.shade100),
          ),
        ),
      ),
    );
  }
}

class _Destination {
  const _Destination(this.branch, this.date, this.time);
  final BranchOption branch;
  final DateTime date;
  final String time;
}

class _DestinationDialog extends StatefulWidget {
  const _DestinationDialog(
      {required this.api, required this.branches, required this.appointment});
  final CitasApi api;
  final List<BranchOption> branches;
  final PlannerAppointment appointment;
  @override
  State<_DestinationDialog> createState() => _DestinationDialogState();
}

class _DestinationDialogState extends State<_DestinationDialog> {
  late BranchOption _branch;
  DateTime _date = limaToday();
  Availability? _availability;
  String? _time, _error;
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    _branch =
        widget.branches.firstWhere((b) => b.id == widget.appointment.branchId);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _time = null;
      _error = null;
      _availability = null;
    });
    try {
      final result = await widget.api.getAvailability(_branch.id, _date);
      if (mounted) setState(() => _availability = result);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Selecciona el nuevo horario'),
        content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
                child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<BranchOption>(
                  key: ValueKey(_branch.id),
                  initialValue: _branch,
                  decoration: const InputDecoration(labelText: 'Sede destino'),
                  items: [
                    for (final b in widget.branches)
                      DropdownMenuItem(value: b, child: Text(b.name))
                  ],
                  onChanged: _loading
                      ? null
                      : (b) {
                          setState(() => _branch = b!);
                          _load();
                        },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<DateTime>(
                  key: ValueKey(_date),
                  initialValue: _date,
                  decoration: const InputDecoration(labelText: 'Fecha destino'),
                  items: [
                    for (var i = 0; i < 15; i++)
                      DropdownMenuItem(
                          value: limaToday().add(Duration(days: i)),
                          child: Text(
                              plannerDate(limaToday().add(Duration(days: i)))))
                  ],
                  onChanged: _loading
                      ? null
                      : (d) {
                          setState(() => _date = d!);
                          _load();
                        },
                ),
                const SizedBox(height: 16),
                if (_loading) const LinearProgressIndicator(),
                if (_error != null) Text(_error!),
                if (_availability != null && !_availability!.isOpen)
                  Text(_availability!.reason ?? 'Sede cerrada.'),
                if (_availability != null &&
                    _availability!.isOpen &&
                    !_availability!.slots.any((s) => s.available))
                  const Text('Sin cupos disponibles.'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in _availability?.slots ?? <AvailabilitySlot>[])
                    if (s.available &&
                        !(_branch.id == widget.appointment.branchId &&
                            plannerDate(_date) == widget.appointment.date &&
                            s.startTime.substring(0, 5) ==
                                widget.appointment.time))
                      ChoiceChip(
                          label: Text(s.startTime.substring(0, 5)),
                          selected: _time == s.startTime.substring(0, 5),
                          onSelected: (_) => setState(
                              () => _time = s.startTime.substring(0, 5))),
                ]),
              ],
            ))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Volver')),
          FilledButton(
              onPressed: _loading || _time == null
                  ? null
                  : () => Navigator.pop(
                      context, _Destination(_branch, _date, _time!)),
              child: const Text('Continuar')),
        ],
      );
}

