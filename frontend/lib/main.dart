import 'package:flutter/material.dart';

import 'api/citas_api.dart';
import 'screens/auth_screens.dart';
import 'screens/planner_screen.dart';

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
    const hondaRed = Color(0xFFCC0000);
    final colorScheme = ColorScheme.fromSeed(seedColor: hondaRed).copyWith(
      primary: hondaRed,
    );

    return MaterialApp(
      title: 'Citas Motos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFFF6F7F8),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF6F7F8),
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          filled: true,
          fillColor: Colors.white,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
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
    return PlannerScreen(
      api: _api,
      user: user,
      onLogout: _logout,
    );
  }
}
