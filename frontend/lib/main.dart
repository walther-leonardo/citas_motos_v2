import 'package:flutter/material.dart';

import 'api/citas_api.dart';
import 'citas_theme.dart';
import 'screens/auth_screens.dart';
import 'screens/planner_screen.dart';
import 'screens/schedule_admin_screen.dart';
import 'screens/user_admin_screen.dart';
import 'screens/export_screen.dart';
import 'screens/catalog_admin_screen.dart';
import 'screens/booking_options_admin_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CitasMotosApp());
}

class CitasMotosApp extends StatefulWidget {
  const CitasMotosApp({super.key});

  @override
  State<CitasMotosApp> createState() => _CitasMotosAppState();
}

class _CitasMotosAppState extends State<CitasMotosApp> {
  late final CitasApi _api;
  ApiUser? _user;
  bool _starting = true;
  int _page = 0;
  int? _lunchBranchId;
  bool? _sidebarExpanded;

  @override
  void initState() {
    super.initState();
    _api = CitasApi();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      await _api.restoreSession();
      if (_api.hasSession) {
        _user = await _api.currentUser();
      }
    } catch (_) {
      await _api.logout();
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _setUser(ApiUser user) {
    setState(() => _user = user);
  }

  Future<void> _logout() async {
    await _api.logout();
    if (mounted) setState(() => _user = null);
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Citas Motos',
      debugShowCheckedModeBanner: false,
      theme: citasTheme(),
      home: _buildHome(),
    );
  }

  Widget _buildHome() {
    if (_starting) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final user = _user;
    if (user == null) {
      return LoginScreen(api: _api, onAuthenticated: _setUser);
    }
    if (user.mustChangePassword) {
      return PasswordChangeScreen(
        api: _api,
        user: user,
        onPasswordChanged: _setUser,
      );
    }
    final admin = user.role == 'supervisor' || user.role == 'superadmin';
    final canExport = admin || user.canExport;
    final maxIndex = (admin ? 3 : 0) +
        (user.role == 'superadmin' ? 1 : 0) + (canExport ? 1 : 0);
    final selected = _page <= maxIndex ? _page : 0;
    final pages = <Widget>[
      PlannerScreen(api: _api, user: user, onLogout: _logout,
        onConfigureLunch: admin ? (branchId) => setState(() {
          _lunchBranchId = branchId;
          _page = 1;
        }) : null),
      if (admin) ScheduleAdminScreen(api: _api, lunchBranchId: _lunchBranchId),
      if (admin) CatalogAdminScreen(api: _api),
      if (admin) BookingOptionsAdminScreen(api: _api),
      if (user.role == 'superadmin') UserAdminScreen(api: _api, currentUser: user),
      if (canExport) ExportScreen(api: _api),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final expanded = _sidebarExpanded ?? constraints.maxWidth >= 1000;
      final motion = !MediaQuery.disableAnimationsOf(context);
      final destinations = <(IconData, String)>[
        (Icons.calendar_view_week_outlined, 'Planner'),
        if (admin) (Icons.tune_outlined, 'Horarios'),
        if (admin) (Icons.category_outlined, 'Servicios'),
        if (admin) (Icons.campaign_outlined, 'Campañas'),
        if (user.role == 'superadmin') (Icons.people_outline, 'Usuarios'),
        if (canExport) (Icons.file_download_outlined, 'Exportar'),
      ];
      final toggleLabel = expanded ? 'Contraer menú' : 'Expandir menú';
      return Scaffold(body: Row(children: [
        AnimatedContainer(
          width: expanded ? 208 : 68,
          duration: motion ? const Duration(milliseconds: 200) : Duration.zero,
          curve: Curves.easeOutCubic,
          color: Colors.white,
          child: LayoutBuilder(builder: (context, sidebar) {
            final showLabels = expanded && sidebar.maxWidth >= 196;
            return ListView(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
              children: [
                _navButton(
                  icon: expanded ? Icons.menu_open : Icons.menu,
                  label: toggleLabel, showLabel: showLabels,
                  onTap: () => setState(() => _sidebarExpanded = !expanded),
                ),
                const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1)),
                for (var index = 0; index < destinations.length; index++)
                  _navButton(
                    icon: destinations[index].$1, label: destinations[index].$2,
                    showLabel: showLabels, selected: index == selected,
                    onTap: () => setState(() { _page = index; _lunchBranchId = null; }),
                  ),
              ],
            );
          }),
        ),
        const VerticalDivider(width: 1),
        Expanded(child: KeyedSubtree(key: ValueKey(selected), child: pages[selected])),
      ]));
    });
  }

  Widget _navButton({
    required IconData icon, required String label, required bool showLabel,
    required VoidCallback onTap, bool selected = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        selected: selected, label: label, button: true,
        child: Tooltip(
          message: showLabel ? '' : label,
          excludeFromSemantics: true,
          child: TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              foregroundColor: selected ? const Color(0xFF244775) : uiInk,
              backgroundColor: selected ? const Color(0xFFE8EFF8) : Colors.transparent,
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: ExcludeSemantics(child: Row(children: [
              Icon(icon, size: 20),
              if (showLabel) ...[
                const SizedBox(width: 12),
                Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
            ])),
          ),
        ),
      ),
    );
  }
}
