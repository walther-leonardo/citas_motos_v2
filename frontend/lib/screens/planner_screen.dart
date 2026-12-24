import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../citas_theme.dart';

import '../api/citas_api.dart';
import 'appointment_edit_dialog.dart';
import 'appointment_search_dialog.dart';
import 'booking_screen.dart';

class PlannerScreen extends StatefulWidget {
  const PlannerScreen(
      {required this.api,
      required this.user,
      required this.onLogout,
      this.onConfigureLunch,
      super.key});
  final CitasApi api;
  final ApiUser user;
  final Future<void> Function() onLogout;
  final ValueChanged<int>? onConfigureLunch;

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

  List<BranchOption> _branches = [];
  BranchOption? _branch;
  PlannerData? _data;
  bool _loading = true, _busy = false, _dialogOpen = false;
  String? _error;
  int _request = 0;
  final _lunchWarnings = ValueNotifier<List<String>>(const []);
  Timer? _lunchTimer;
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
    _lunchTimer?.cancel();
    _lunchWarnings.dispose();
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

  void _dismissLunchWarning() {
    _lunchTimer?.cancel();
    _lunchWarnings.value = const [];
  }

  void _showLunchWarning(List<String> warnings) {
    _dismissLunchWarning();
    if (warnings.isEmpty ||
        !const {'superadmin', 'supervisor'}.contains(widget.user.role)) {
      return;
    }
    _lunchWarnings.value = warnings;
    _lunchTimer = Timer(const Duration(seconds: 30), _dismissLunchWarning);
  }

  Future<void> _refresh() async {
    _dismissLunchWarning();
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
      if (mounted && request == _request) {
        setState(() => _data = result);
        _showLunchWarning(result.lunchWarnings);
      }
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
    if (_busy || _dialogOpen || _loading || _branch == null || _data == null) return;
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
    final motion = !MediaQuery.disableAnimationsOf(context);
    return Scaffold(
        appBar: AppBar(
          title: Row(children: [
            AnimatedContainer(
              duration: motion ? const Duration(milliseconds: 220) : Duration.zero,
              width: 5, height: 24,
              decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 12),
            Expanded(child: SectionTitle('Planner · ${_branch?.name ?? 'Citas Motos'}')),
          ]),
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
        body: Stack(children: [Column(children: [
          Align(alignment: Alignment.centerLeft, child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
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
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Sede', isDense: true),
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
                      onPressed: _loading || _busy || _data == null ? null : () => _book(),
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
                      'Verde: cita · Ámbar: reserva temporal · Blanco: libre · Borde violeta: almuerzo',
                      style: TextStyle(fontSize: 12)),
                ],
              ))),
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Doble clic: agendar o abrir cita. Arrastra una placa a un espacio libre o al tacho.',
                    style: TextStyle(fontSize: 12),
                  ))),
          SizedBox(
            height: 2,
            child: (_loading && _data != null) || _busy
                ? const LinearProgressIndicator(
                    semanticsLabel: 'Actualizando planner', minHeight: 2)
                : null,
          ),
          if (_error != null)
            MaterialBanner(
              content: Text(_branches.isEmpty && _error == 'No hay sedes activas.'
                  ? _error!
                  : 'No se pudo cargar el planner. Revisa la conexión e inténtalo de nuevo.'),
              actions: [
                TextButton(
                  onPressed: _branch == null ? _initialize : _refresh,
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          Expanded(child: switch ((_loading, _data)) {
            (true, null) => const _PlannerSkeleton(),
            (_, null) => const SizedBox.expand(),
            _ => TweenAnimationBuilder<double>(
              key: ValueKey(_branch?.id),
              tween: Tween(begin: motion ? 0 : 1, end: 1),
              duration: motion ? const Duration(milliseconds: 210) : Duration.zero,
              curve: Curves.easeOut,
              child: AbsorbPointer(absorbing: _loading || _busy, child: _grid()),
              builder: (context, opacity, child) => Opacity(opacity: opacity, child: child),
            ),
          }),
        ]),
          Positioned(left: 12, bottom: 16, right: 12, child: Align(
            alignment: Alignment.bottomLeft,
            child: _lunchToast(),
          )),
        ]),
    );
  }

  Widget _lunchToast() => ValueListenableBuilder<List<String>>(
    valueListenable: _lunchWarnings,
    builder: (context, warnings, _) {
      if (warnings.isEmpty) return const SizedBox.shrink();
      final branchId = _branch?.id;
      return Semantics(
        liveRegion: true,
        container: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 450),
          child: Card(
            elevation: 4,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 8),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.lunch_dining_outlined, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Almuerzo · ${_branch?.name ?? ''}',
                    style: Theme.of(context).textTheme.titleMedium)),
                  IconButton(tooltip: 'Cerrar aviso de almuerzo',
                    onPressed: _dismissLunchWarning, icon: const Icon(Icons.close)),
                ]),
                for (final issue in warnings) Text(issue),
                if (branchId != null && widget.onConfigureLunch != null)
                  TextButton(
                    onPressed: () {
                      _dismissLunchWarning();
                      widget.onConfigureLunch!(branchId);
                    },
                    child: const Text('Configurar almuerzo'),
                  ),
              ]),
            ),
          ),
        ),
      );
    },
  );

  bool _canDrop(PlannerAppointment appointment) =>
      !_loading && !_busy && !_dialogOpen && _data != null &&
      appointment.branchId == _branch?.id;

  Widget _trash() => DragTarget<PlannerAppointment>(
        onWillAcceptWithDetails: (details) => _canDrop(details.data),
        onAcceptWithDetails: (details) {
          if (_canDrop(details.data)) _cancel(details.data);
        },
        builder: (context, candidates, rejected) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            border: Border.all(
                color: candidates.isEmpty ? Colors.grey.shade400 : Colors.red),
            color: candidates.isEmpty ? Colors.white : Colors.red.shade100,
            borderRadius: BorderRadius.circular(uiControlRadius),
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
    if (days.isEmpty) {
      return const Center(child: Text('No hay días para mostrar.'));
    }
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
    String? lunchAt(int space) {
      final period = slot.lunchPeriods[space];
      if (period == null || space > slot.capacity) return null;
      return 'Almuerzo · Espacio $space · ${period.start}–${period.end}';
    }
    final cells = <Widget>[
      for (var index = 0; index < slot.appointments.length; index++)
        _appointmentCell(slot.appointments[index], lunchAt(index + 1)),
    ];
    // Off-grid bookings consume capacity in their containing interval.
    final unavailable =
        math.max(0, slot.capacity - slot.appointments.length - slot.free);
    for (var i = 0; i < unavailable; i++) {
      final lunch = lunchAt(cells.length + 1);
      final tile = _tile(i < slot.held ? 'Reserva' : 'Ocupado',
        i < slot.held ? Colors.amber.shade100 : Colors.grey.shade300, lunch: lunch);
      cells.add(lunch == null ? tile : Tooltip(message: lunch, child: tile));
    }
    for (var i = 0; i < slot.free; i++) {
      cells.add(_freeCell(day, slot, lunchAt(cells.length + 1)));
    }
    if (cells.isEmpty) cells.add(_tile('-', Colors.grey.shade200));
    return Row(children: [for (final c in cells) Expanded(child: c)]);
  }

  Widget _tile(String label, Color color, {String? lunch}) => Container(
        alignment: Alignment.center,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
            color: color,
            gradient: lunch == null ? null : LinearGradient(
              colors: [Color.alphaBlend(const Color(0x308267A6), color), color],
              stops: const [0, 0.45],
            ),
            border: Border.all(color: uiBorder),
            borderRadius: BorderRadius.circular(uiCellRadius)),
        foregroundDecoration: lunch == null ? null : const BoxDecoration(
          border: Border.fromBorderSide(BorderSide(color: Color(0xFF8267A6), width: 2)),
          borderRadius: BorderRadius.all(Radius.circular(uiCellRadius)),
        ),
        child: Text(label,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      );

  Widget _appointmentCell(PlannerAppointment appointment, String? lunch) {
    final tile = Tooltip(
      message: lunch == null ? appointment.summary : '$lunch\n${appointment.summary}',
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          onDoubleTap: () => _details(appointment),
          child: _tile(appointment.plate, const Color(0xFFDCEFE2), lunch: lunch),
        ),
      ),
    );
    return Draggable<PlannerAppointment>(
      data: appointment,
      maxSimultaneousDrags: _canDrop(appointment) ? 1 : 0,
      onDragStarted: _startDragScroll,
      onDragUpdate: (details) => _dragPosition = details.globalPosition,
      onDragEnd: (_) => _stopDragScroll(),
      feedback: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(uiCellRadius),
          child: SizedBox(
              width: 100,
              height: 40,
              child: _tile(appointment.plate, const Color(0xFFDCEFE2)))),
      childWhenDragging: Opacity(opacity: 0.35, child: tile),
      child: tile,
    );
  }

  Widget _freeCell(PlannerDay day, PlannerSlot slot, String? lunch) {
    if (!slot.bookable)
      return Tooltip(
          message: lunch == null ? 'Horario pasado.' : '$lunch\nHorario pasado.',
          child: _tile('-', Colors.grey.shade100, lunch: lunch));
    return DragTarget<PlannerAppointment>(
      onWillAcceptWithDetails: (details) =>
          _canDrop(details.data) &&
          !(details.data.date == plannerDate(day.date) &&
              details.data.time == slot.time),
      onAcceptWithDetails: (details) {
        if (_canDrop(details.data)) {
          _move(details.data, _branch!, day.date, slot.time);
        }
      },
      builder: (context, candidates, rejected) => Tooltip(
        message:
            '${lunch == null ? '' : '$lunch\n'}Doble clic para agendar · ${plannerDate(day.date)} ${slot.time}',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onDoubleTap: () => _book(date: day.date, time: slot.time),
            child: _tile(candidates.isEmpty ? '+' : 'Mover aquí',
                candidates.isEmpty ? Colors.white : Colors.blue.shade100, lunch: lunch),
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



class _PlannerSkeleton extends StatefulWidget {
  const _PlannerSkeleton();
  @override
  State<_PlannerSkeleton> createState() => _PlannerSkeletonState();
}

class _PlannerSkeletonState extends State<_PlannerSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget bar({double? width, required double height}) => Container(
      width: width, height: height,
      margin: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFFE4E9EF),
        borderRadius: BorderRadius.circular(uiCellRadius),
      ),
    );
    final placeholders = Padding(
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(builder: (context, box) {
        final columns = math.max(1, ((box.maxWidth - 64) / 184).ceil());
        final rows = math.max(0, ((box.maxHeight - 74) / 44).floor());
        return ClipRect(child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: 64.0 + columns * 184,
          maxWidth: 64.0 + columns * 184,
          child: Column(children: [
            Row(children: [
              SizedBox(width: 64, child: Center(child: bar(width: 27, height: 10))),
              for (var i = 0; i < columns; i++) SizedBox(width: 184, child: bar(height: 68)),
            ]),
            for (var row = 0; row < rows; row++)
              Row(children: [
                SizedBox(width: 64, child: Center(child: bar(width: 27, height: 10))),
                for (var cell = 0; cell < columns * 2; cell++)
                  SizedBox(width: 92, child: bar(height: 40)),
              ]),
          ]),
        ));
      }),
    );
    return Semantics(
      label: 'Cargando planner…', liveRegion: true,
      child: ExcludeSemantics(child: IgnorePointer(
        child: MediaQuery.disableAnimationsOf(context) ? placeholders : AnimatedBuilder(
          animation: _sweep, child: RepaintBoundary(child: placeholders),
          builder: (context, child) => ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              final x = -2 + 4 * _sweep.value;
              return LinearGradient(
                begin: Alignment(x - 1, 0), end: Alignment(x + 1, 0),
                colors: const [Colors.transparent, Color(0x55FFFFFF), Colors.transparent],
              ).createShader(bounds);
            },
            child: child,
          ),
        ),
      )),
    );
  }
}
