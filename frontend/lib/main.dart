import 'package:flutter/material.dart';

import 'api/citas_api.dart';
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
    const green = Color(0xFF34A853);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: green,
      surface: Colors.white,
      brightness: Brightness.light,
    ).copyWith(
      primary: green,
      onPrimary: const Color(0xFF102B1A),
      secondary: const Color(0xFF4285F4),
    );

    return MaterialApp(
      title: 'Citas Motos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFFF7F9FB),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          filled: true,
          fillColor: Colors.white,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: Color(0xFFE5E7EB)),
          ),
        ),
      ),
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
      PlannerScreen(api: _api, user: user, onLogout: _logout),
      if (admin) ScheduleAdminScreen(api: _api),
      if (admin) CatalogAdminScreen(api: _api),
      if (admin) BookingOptionsAdminScreen(api: _api),
      if (user.role == 'superadmin') UserAdminScreen(api: _api, currentUser: user),
      if (canExport) ExportScreen(api: _api),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 1000;
      final navigation = NavigationRail(
        extended: wide,
        selectedIndex: selected,
        labelType: wide ? NavigationRailLabelType.none : NavigationRailLabelType.all,
        backgroundColor: Colors.white,
        onDestinationSelected: (index) => setState(() => _page = index),
        destinations: [
          const NavigationRailDestination(
            icon: Icon(Icons.calendar_view_week_outlined),
            selectedIcon: Icon(Icons.calendar_view_week),
            label: Text('Planner'),
          ),
          if (admin) const NavigationRailDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune),
            label: Text('Horarios'),
          ),
          if (admin) const NavigationRailDestination(
            icon: Icon(Icons.category_outlined),
            selectedIcon: Icon(Icons.category),
            label: Text('Servicios'),
          ),
          if (admin) const NavigationRailDestination(
            icon: Icon(Icons.campaign_outlined),
            selectedIcon: Icon(Icons.campaign),
            label: Text('Campañas'),
          ),
          if (user.role == 'superadmin') const NavigationRailDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: Text('Usuarios'),
          ),
          if (canExport) const NavigationRailDestination(
            icon: Icon(Icons.file_download_outlined),
            selectedIcon: Icon(Icons.file_download),
            label: Text('Exportar'),
          ),
        ],
      );
      return Scaffold(body: Row(children: [
        navigation,
        const VerticalDivider(width: 1),
        Expanded(child: pages[selected]),
      ]));
    });
  }
}

