import 'package:flutter/material.dart';
import '../citas_theme.dart';

import '../api/citas_api.dart';

const _roleLabels = {
  'operator': 'Operador',
  'supervisor': 'Supervisor',
  'superadmin': 'Superadministrador',
};

class UserAdminScreen extends StatefulWidget {
  const UserAdminScreen({required this.api, required this.currentUser, super.key});
  final CitasApi api;
  final ApiUser currentUser;

  @override
  State<UserAdminScreen> createState() => _UserAdminScreenState();
}

class _UserAdminScreenState extends State<UserAdminScreen> {
  List<ManagedUser> _users = [];
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() { _loading = true; _error = null; });
    try {
      final users = await widget.api.getUsers();
      if (mounted) setState(() => _users = users);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      await action();
      if (mounted) await _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmar')),
          ],
        ),
      ) ?? false;

  Future<void> _showPassword(String username, String password) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('Clave temporal · $username'),
        content: SizedBox(
          width: 400,
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Copia y entrega esta clave al usuario. Solo se muestra ahora; deberá cambiarla al ingresar.'),
              const SizedBox(height: 16),
              SelectableText(password, style: Theme.of(context).textTheme.titleLarge),
            ]),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Ya copié la clave'))],
      ),
    );
  }

  Future<void> _create() async {
    final data = await showDialog<({String username, String name, String role, bool export})>(
      context: context,
      builder: (context) => const _UserFormDialog(),
    );
    if (data == null || !mounted) return;
    await _perform(() async {
      final password = await widget.api.createUser(
        username: data.username, displayName: data.name,
        role: data.role, canExport: data.export,
      );
      await _showPassword(data.username, password);
    });
  }

  Future<void> _changeAccess(ManagedUser user) async {
    final data = await showDialog<({String role, bool export})>(
      context: context,
      builder: (context) => _UserFormDialog(existing: user),
    );
    if (data == null || !mounted) return;
    await _perform(() => widget.api.updateUserAccess(user.id, data.role, data.export));
  }

  Future<void> _resetPassword(ManagedUser user) async {
    if (!await _confirm('Restablecer clave de ${user.username}',
        'La clave anterior y las sesiones abiertas dejarán de funcionar.')) return;
    await _perform(() async {
      final password = await widget.api.resetUserPassword(user.id);
      await _showPassword(user.username, password);
    });
  }

  Future<void> _toggleActive(ManagedUser user) async {
    final verb = user.isActive ? 'Desactivar' : 'Activar';
    if (!await _confirm('$verb a ${user.username}', user.isActive
        ? 'Se cerrará su acceso a la aplicación.'
        : 'Podrá volver a iniciar sesión.')) return;
    await _perform(() => widget.api.setUserActive(user.id, !user.isActive));
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(uiPagePadding),
    children: [
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12, children: [
          SectionTitle('Usuarios y permisos', style: Theme.of(context).textTheme.headlineMedium),
          FilledButton.icon(onPressed: _loading || _busy ? null : _create,
              icon: const Icon(Icons.person_add_alt_1), label: const Text('Crear usuario')),
        ]),
      const SizedBox(height: 8),
      const Text('La clave temporal se muestra una sola vez. Los nuevos usuarios la cambian al ingresar.'),
      if (_loading || _busy) const LinearProgressIndicator(),
      if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      const SizedBox(height: 16),
      for (final user in _users)
        Card(child: Padding(padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 12, runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(width: 290, child: ListTile(
                title: Text(user.displayName),
                subtitle: Text('@${user.username} · ${_roleLabels[user.role] ?? user.role}'),
              )),
              Chip(label: Text(user.isActive ? 'Activo' : 'Inactivo')),
              if (user.canExport) const Chip(label: Text('Puede exportar')),
              if (user.mustChangePassword) const Chip(label: Text('Cambio de clave pendiente')),
              OutlinedButton(onPressed: _busy || user.id == widget.currentUser.id
                  ? null : () => _changeAccess(user), child: const Text('Permisos')),
              OutlinedButton(onPressed: _busy ? null : () => _resetPassword(user),
                  child: const Text('Restablecer clave')),
              TextButton(onPressed: _busy || user.id == widget.currentUser.id
                  ? null : () => _toggleActive(user),
                  child: Text(user.isActive ? 'Desactivar' : 'Activar')),
            ]),
        )),
      if (!_loading && _users.isEmpty) const Text('Aún no hay usuarios.'),
    ],
  );
}

class _UserFormDialog extends StatefulWidget {
  const _UserFormDialog({this.existing});
  final ManagedUser? existing;
  @override
  State<_UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends State<_UserFormDialog> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController(), _name = TextEditingController();
  late String _role;
  late bool _canExport;

  @override
  void initState() {
    super.initState();
    _role = widget.existing?.role ?? 'operator';
    _canExport = widget.existing?.canExport ?? false;
  }

  @override
  void dispose() {
    _username.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'Nuevo usuario' : 'Permisos de ${widget.existing!.username}'),
    content: SizedBox(width: 440, child: Form(key: _form,
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (widget.existing == null) ...[
          TextFormField(controller: _username,
            decoration: const InputDecoration(labelText: 'Usuario'),
            validator: (v) => RegExp(r'^[a-z0-9._-]{3,80}$').hasMatch(v?.trim().toLowerCase() ?? '')
                ? null : '3 a 80 caracteres: letras, números, punto, guion o guion bajo.'),
          const SizedBox(height: 12),
          TextFormField(controller: _name,
            decoration: const InputDecoration(labelText: 'Nombre visible'),
            validator: (v) => (v?.trim().isEmpty ?? true) ? 'Escribe el nombre.' : null),
          const SizedBox(height: 12),
        ],
        DropdownButtonFormField<String>(
          initialValue: _role,
          decoration: const InputDecoration(labelText: 'Rol'),
          items: [for (final entry in _roleLabels.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value))],
          onChanged: (value) => setState(() => _role = value!),
        ),
        SwitchListTile(
          title: const Text('Permitir exportar a Excel'),
          value: _canExport,
          onChanged: (value) => setState(() => _canExport = value),
        ),
      ])))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Volver')),
      FilledButton(onPressed: () {
        if (!_form.currentState!.validate()) return;
        if (widget.existing == null) {
          Navigator.pop(context, (username: _username.text.trim().toLowerCase(),
              name: _name.text.trim(), role: _role, export: _canExport));
        } else {
          Navigator.pop(context, (role: _role, export: _canExport));
        }
      }, child: const Text('Guardar')),
    ],
  );
}

