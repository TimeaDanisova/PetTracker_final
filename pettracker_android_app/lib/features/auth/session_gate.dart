import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pettracker_app/features/pets/pets_screen.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';
import '../home/home_shell.dart';
import 'auth_service.dart';
import 'login_screen.dart';

class SessionGate extends StatefulWidget {
  const SessionGate({super.key});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  bool _loading = true;
  bool _loggedIn = false;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    const storage = FlutterSecureStorage();
    final api = ApiClient(AppConfig.baseUrl, storage);
    final auth = AuthService(api);

    final loggedIn = await auth.hasValidSession();

    if (!mounted) return;

    setState(() {
      _loggedIn = loggedIn;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return _loggedIn ? const HomeShell() : const LoginScreen();
  }
}