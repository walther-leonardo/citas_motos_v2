import 'package:flutter/material.dart';

import '../api/citas_api.dart';

/// Returns the selected appointment, or null if the dialog was closed.
class AppointmentSearchDialog extends StatefulWidget {
  const AppointmentSearchDialog({required this.api, this.selectLabel = 'Abrir cita', super.key});

  final CitasApi api;
  final String selectLabel;

  @override
  State<AppointmentSearchDialog> createState() => _AppointmentSearchDialogState();
}

class _AppointmentSearchDialogState extends State<AppointmentSearchDialog> {
  static const _pageSize = 20;
  final _query = TextEditingController();
  AppointmentSearchPage? _page;
  String? _error;
  String _searched = '';
  int _offset = 0, _request = 0;
  bool _loading = false;

  @override
  void dispose() {
    _request++;
    _query.dispose();
    super.dispose();
  }

  Future<void> _search({int offset = 0}) async {
    final term = _query.text.trim();
    if (term.length < 2) {
      setState(() {
        _error = 'Escribe al menos dos caracteres.';
        _page = null;
      });
      return;
    }
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      _searched = term;
      _page = null;
    });
    try {
      final result = await widget.api.searchAppointments(term,
          limit: _pageSize, offset: offset);
      if (mounted && request == _request) {
        setState(() {
          _offset = offset;
          _page = result;
        });
      }
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = e.toString());
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Buscar citas e historial'),
        content: SizedBox(
          width: 720,
          height: 570,
          child: Column(children: [
            TextField(
              controller: _query,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Placa, DNI, teléfono o nombre',
                suffixIcon: IconButton(
                  tooltip: 'Buscar',
                  onPressed: _loading ? null : _search,
                  icon: const Icon(Icons.search),
                ),
              ),
              onSubmitted: (_) => _search(),
            ),
            const SizedBox(height: 8),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (_page != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text('${_page!.total} cita(s) para «$_searched» · más recientes primero'),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: _page == null
                  ? const Center(child: Text('Busca una cita para consultar su historial.'))
                  : _page!.items.isEmpty
                      ? const Center(child: Text('Sin resultados.'))
                      : ListView.builder(
                          itemCount: _page!.items.length,
                          itemBuilder: (context, index) {
                            final item = _page!.items[index];
                            final status = switch (item.text('status')) {
                              'scheduled' => 'Agendada',
                              'cancelled' => 'Cancelada',
                              'rescheduled' => 'Reprogramada',
                              final value => value,
                            };
                            final cardColor = switch (item.text('status')) {
                              'cancelled' => const Color(0xFFF1F3F4),
                              'rescheduled' => const Color(0xFFFEF7E0),
                              _ => const Color(0xFFE8F0FE),
                            };
                            return Card(
                              color: cardColor,
                              child: ExpansionTile(
                                title: Text('${item.plate} · ${item.text('customer_name')} · #${item.id}'),
                                subtitle: Text('${item.text('service_level_2_snapshot')} · ${item.text('service_level_3_snapshot')} · ${item.date} ${item.time} · $status'),
                                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SelectableText(item.summary),
                                  const SizedBox(height: 8),
                                  Wrap(spacing: 8, children: [
                                    TextButton.icon(
                                      onPressed: _loading ? null : () {
                                        _query.text = item.plate;
                                        _search();
                                      },
                                      icon: const Icon(Icons.history),
                                      label: const Text('Historial de placa'),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(context, item),
                                      child: Text(widget.selectLabel),
                                    ),
                                  ]),
                                ],
                              ),
                            );
                          },
                        ),
            ),
            if (_page != null)
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                IconButton(
                  tooltip: 'Página anterior',
                  onPressed: _loading || _offset == 0
                      ? null : () => _search(offset: (_offset - _pageSize).clamp(0, _offset)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${_page!.total == 0 ? 0 : _offset + 1}-${_offset + _page!.items.length} de ${_page!.total}'),
                IconButton(
                  tooltip: 'Página siguiente',
                  onPressed: _loading || !_page!.hasMore
                      ? null : () => _search(offset: _offset + _pageSize),
                  icon: const Icon(Icons.chevron_right),
                ),
              ]),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar'))],
      );
}

