import 'package:flutter/material.dart';
import '../citas_theme.dart';

import '../api/citas_api.dart';

class CatalogAdminScreen extends StatefulWidget {
  const CatalogAdminScreen({required this.api, super.key});
  final CitasApi api;

  @override
  State<CatalogAdminScreen> createState() => _CatalogAdminScreenState();
}

class _CatalogAdminScreenState extends State<CatalogAdminScreen> {
  List<CatalogEntry> _one = [], _two = [], _three = [];
  int _level = 1;
  int? _selectedOne, _selectedTwo;
  String _filter = '';
  String? _error;
  bool _busy = false, _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final result = await Future.wait([
        widget.api.getCatalogEntries(1), widget.api.getCatalogEntries(2),
        widget.api.getCatalogEntries(3),
      ]);
      if (!mounted) return;
      setState(() {
        _one = result[0]; _two = result[1]; _three = result[2];
        if (!_one.any((item) => item.id == _selectedOne)) {
          _selectedOne = _one.isEmpty ? null : _one.first.id;
        }
        final children = _two.where((item) => item.parentId == _selectedOne);
        if (!children.any((item) => item.id == _selectedTwo)) {
          _selectedTwo = children.isEmpty ? null : children.first.id;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<CatalogEntry> get _items {
    final values = switch (_level) {
      1 => _one,
      2 => _two.where((item) => item.parentId == _selectedOne).toList(),
      _ => _three.where((item) => item.parentId == _selectedTwo).toList(),
    };
    return values.where((item) => item.name.toLowerCase().contains(_filter.toLowerCase())).toList();
  }

  int? get _parentId => switch (_level) {
    2 => _selectedOne,
    3 => _selectedTwo,
    _ => null,
  };

  bool get _parentActive {
    if (_level == 1) return true;
    final first = _one.where((item) => item.id == _selectedOne);
    if (first.isEmpty || !first.first.isActive) return false;
    if (_level == 2) return true;
    return _two.any((item) =>
        item.id == _selectedTwo && item.parentId == _selectedOne && item.isActive);
  }

  Future<void> _perform(Future<void> Function() change) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      await change();
      if (mounted) await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([CatalogEntry? entry]) async {
    final level = _level, parentId = _parentId;
    final result = await showDialog<({String name, int order})>(
      context: context,
      builder: (_) => _CatalogForm(
        entry: entry,
        maxLength: level == 1 ? 120 : level == 2 ? 160 : 180,
        defaultOrder: entry?.sortOrder ??
            (_items.isEmpty ? 1 : _items.map((item) => item.sortOrder).reduce((a, b) => a > b ? a : b) + 1),
      ),
    );
    if (result == null || !mounted) return;
    await _perform(() => entry == null
        ? widget.api.createCatalogEntry(level, result.name, result.order, parentId)
        : widget.api.updateCatalogEntry(level, entry, result.name, result.order, entry.isActive));
  }

  Future<void> _setActive(CatalogEntry entry, bool active) async {
    if (!active) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('¿Desactivar ${entry.name}?'),
          content: const Text('Dejará de ofrecerse en citas nuevas. Las citas históricas conservarán el servicio registrado.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Desactivar')),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
    }
    final level = _level;
    await _perform(() => widget.api.updateCatalogEntry(
        level, entry, entry.name, entry.sortOrder, active));
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(uiPagePadding),
    children: [
      SectionTitle('Catálogo de servicios', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      const Text('Administra los tres niveles del catálogo. Las citas existentes conservan el texto guardado al agendar.'),
      const SizedBox(height: 16),
      if (_loading || _busy) const LinearProgressIndicator(),
      if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(width: 170, child: DropdownButtonFormField<int>(
          initialValue: _level,
          decoration: const InputDecoration(labelText: 'Nivel'),
          items: const [
            DropdownMenuItem(value: 1, child: Text('Nivel 1')),
            DropdownMenuItem(value: 2, child: Text('Nivel 2')),
            DropdownMenuItem(value: 3, child: Text('Nivel 3')),
          ],
          onChanged: _busy ? null : (value) => setState(() { _level = value!; _filter = ''; }),
        )),
        if (_level >= 2) SizedBox(width: 230, child: DropdownButtonFormField<int>(
          key: ValueKey('one-$_selectedOne'),
          initialValue: _selectedOne,
          decoration: const InputDecoration(labelText: 'Nivel 1'),
          items: [for (final item in _one) DropdownMenuItem(
              value: item.id, child: Text(item.name + (item.isActive ? '' : ' (inactivo)')))],
          onChanged: _busy ? null : (value) => setState(() {
            _selectedOne = value;
            final children = _two.where((item) => item.parentId == value);
            _selectedTwo = children.isEmpty ? null : children.first.id;
          }),
        )),
        if (_level == 3) SizedBox(width: 230, child: DropdownButtonFormField<int>(
          key: ValueKey('two-$_selectedTwo'),
          initialValue: _selectedTwo,
          decoration: const InputDecoration(labelText: 'Nivel 2'),
          items: [for (final item in _two.where((item) => item.parentId == _selectedOne))
            DropdownMenuItem(value: item.id,
                child: Text(item.name + (item.isActive ? '' : ' (inactivo)')))],
          onChanged: _busy ? null : (value) => setState(() => _selectedTwo = value),
        )),
        FilledButton.icon(
          onPressed: _loading || _busy || !_parentActive ? null : () => _edit(),
          icon: const Icon(Icons.add), label: Text('Añadir nivel $_level'),
        ),
      ]),
      if (!_parentActive) const Padding(padding: EdgeInsets.all(8),
        child: Text('Activa el nivel superior para añadir servicios aquí.')),
      const SizedBox(height: 12),
      SizedBox(width: 300, child: TextField(
        decoration: const InputDecoration(labelText: 'Filtrar por nombre', prefixIcon: Icon(Icons.search)),
        onChanged: (value) => setState(() => _filter = value),
      )),
      const SizedBox(height: 12),
      for (final entry in _items) Card(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Wrap(alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
            SizedBox(width: 320, child: ListTile(
              title: Text(entry.name),
              subtitle: Text('Orden ${entry.sortOrder} · ${entry.isActive ? 'Activo' : 'Inactivo'}'),
            )),
            TextButton.icon(onPressed: _busy ? null : () => _edit(entry),
              icon: const Icon(Icons.edit_outlined), label: const Text('Editar')),
            Switch(value: entry.isActive,
              onChanged: _busy || !_parentActive && !entry.isActive
                  ? null : (active) => _setActive(entry, active)),
          ]),
      )),
      if (!_loading && _items.isEmpty) const Padding(padding: EdgeInsets.all(12),
          child: Text('No hay servicios en esta selección.')),
    ],
  );
}

class _CatalogForm extends StatefulWidget {
  const _CatalogForm({this.entry, required this.maxLength, required this.defaultOrder});
  final CatalogEntry? entry;
  final int maxLength, defaultOrder;
  @override
  State<_CatalogForm> createState() => _CatalogFormState();
}

class _CatalogFormState extends State<_CatalogForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name, _order;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.entry?.name ?? '');
    _order = TextEditingController(text: '${widget.defaultOrder}');
  }

  @override
  void dispose() {
    _name.dispose(); _order.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.entry == null ? 'Añadir servicio' : 'Editar servicio'),
    content: SizedBox(width: 420, child: Form(key: _formKey,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: _name, autofocus: true,
          decoration: const InputDecoration(labelText: 'Nombre'),
          maxLength: widget.maxLength,
          validator: (value) => (value?.trim().isEmpty ?? true) ? 'Escribe el nombre.' : null),
        TextFormField(controller: _order,
          decoration: const InputDecoration(labelText: 'Orden de aparición'),
          keyboardType: TextInputType.number,
          validator: (value) {
            final number = int.tryParse(value ?? '');
            return number == null || number < 0 || number > 65535
                ? 'Escribe un número entre 0 y 65535.' : null;
          }),
      ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Volver')),
      FilledButton(onPressed: () {
        if (_formKey.currentState!.validate()) {
          Navigator.pop(context, (name: _name.text.trim(), order: int.parse(_order.text)));
        }
      }, child: const Text('Guardar')),
    ],
  );
}

