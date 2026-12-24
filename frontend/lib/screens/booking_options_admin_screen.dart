import 'package:flutter/material.dart';
import '../citas_theme.dart';

import '../api/citas_api.dart';

class BookingOptionsAdminScreen extends StatefulWidget {
  const BookingOptionsAdminScreen({required this.api, super.key});
  final CitasApi api;

  @override
  State<BookingOptionsAdminScreen> createState() => _BookingOptionsAdminScreenState();
}

class _BookingOptionsAdminScreenState extends State<BookingOptionsAdminScreen> {
  BookingOptions? _options;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final options = await widget.api.getAdminBookingOptions();
      if (mounted) setState(() {
        _options = options;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _saveSettings({bool? direction, bool? campaign}) async {
    final current = _options;
    if (current == null) return;
    await _run(() => widget.api.saveBookingSettings(
      direction ?? current.requireCallDirection,
      campaign ?? current.requireCampaign,
    ));
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() { _busy = true; _error = null; });
    try {
      await action();
      await _reload();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editCampaign([CampaignOption? campaign]) async {
    final controller = TextEditingController(text: campaign?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(campaign == null ? 'Nueva campaña' : 'Editar campaña'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 160,
          decoration: const InputDecoration(labelText: 'Nombre de campaña'),
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
          },
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context),
              child: const Text('Volver')),
          FilledButton(onPressed: () {
            if (controller.text.trim().isNotEmpty) {
              Navigator.pop(context, controller.text.trim());
            }
          }, child: const Text('Guardar')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    await _run(() => campaign == null
        ? widget.api.createCampaign(name)
        : widget.api.renameCampaign(campaign, name));
  }

  @override
  Widget build(BuildContext context) {
    final options = _options;
    return Scaffold(
      appBar: AppBar(title: const SectionTitle('Origen y campañas')),
      body: options == null
          ? Center(child: _error == null
              ? const CircularProgressIndicator()
              : TextButton(onPressed: _reload, child: Text(_error!)))
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text('Datos para el seguimiento de citas',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                const Text('Define qué campos debe completar el equipo al agendar. '
                    'Las citas anteriores conservan sus datos.'),
                const SizedBox(height: 20),
                SwitchListTile(
                  title: const Text('Origen de llamada obligatorio'),
                  subtitle: const Text('Entrante: llamó el cliente. Saliente: llamó la teleoperadora.'),
                  value: options.requireCallDirection,
                  onChanged: _busy ? null : (v) => _saveSettings(direction: v),
                ),
                SwitchListTile(
                  title: const Text('Campaña obligatoria'),
                  subtitle: const Text('Antes de activarlo, agrega al menos una campaña.'),
                  value: options.requireCampaign,
                  onChanged: _busy || options.campaigns.every((c) => !c.isActive)
                      && !options.requireCampaign
                      ? null : (v) => _saveSettings(campaign: v),
                ),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: Text('Campañas',
                      style: Theme.of(context).textTheme.titleLarge)),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _editCampaign(),
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar'),
                  ),
                ]),
                const SizedBox(height: 8),
                for (final item in options.campaigns)
                  Card(child: ListTile(
                    title: Text(item.name),
                    subtitle: Text(item.isActive
                        ? 'Disponible para agendar'
                        : 'Inactiva · el historial se conserva'),
                    trailing: Wrap(spacing: 4, children: [
                      IconButton(
                        tooltip: 'Editar',
                        onPressed: _busy ? null : () => _editCampaign(item),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: item.isActive ? 'Retirar del formulario' : 'Reactivar',
                        onPressed: _busy ||
                            (item.isActive && options.requireCampaign &&
                            options.campaigns.where((c) => c.isActive).length == 1)
                            ? null
                            : () => _run(() => widget.api.setCampaignActive(
                                item.id, !item.isActive)),
                        icon: Icon(item.isActive
                            ? Icons.archive_outlined : Icons.unarchive_outlined),
                      ),
                    ]),
                  )),
                if (_error != null) Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!, style: TextStyle(
                      color: Theme.of(context).colorScheme.error)),
                ),
              ],
            ),
    );
  }
}
