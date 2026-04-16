import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';
import '../home/home_shell.dart';
import 'auth_service.dart';
import 'auth_scaffold.dart';
import 'register_screen.dart';

import '../../core/push_notifications.dart';
import '../push/push_service.dart';
import 'dart:developer' as dev;

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _loading = false;
  String? _error;

  // --- Pridané funkcie pre obnovu hesla ---

  Future<void> _forgotPasswordDialog() async {
    // Predvyplníme email z poľa na prihlásenie, ak tam niečo je
    final ctrl = TextEditingController(text: _email.text.trim());

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Obnova hesla'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Zadajte váš email a my vám pošleme inštrukcie na obnovu hesla.'),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Zrušiť'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Poslať'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    final email = ctrl.text.trim();
    if (email.isEmpty) return;

    await _sendResetEmail(email);
  }

  Future<void> _sendResetEmail(String email) async {
    try {
      final api = ApiClient(AppConfig.baseUrl, const FlutterSecureStorage());
      // Endpoint bez nutnosti tokenu
      await api.dio.post('/forgot-password', data: {'email': email});

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ak účet existuje, poslali sme email na obnovu hesla.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nepodarilo sa odoslať email. Skús neskôr.')),
      );
    }
  }


  Future<void> _doLogin() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      const storage = FlutterSecureStorage();
      final api = ApiClient(AppConfig.baseUrl, storage);
      final auth = AuthService(api);

      dev.log('LOGIN baseUrl: ${AppConfig.baseUrl}');

      final token = await auth.login(
        email: _email.text.trim(),
        password: _password.text,
      );

      await auth.saveToken(token);

      final fcmToken = await PushNotifications.initAndGetToken();
      if (fcmToken != null && fcmToken.isNotEmpty) {
        final push = PushService(api);
        await push.registerToken(fcmToken);
      }

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomeShell()),
        (route) => false,
      );
    } on DioException catch (e, st) {
      dev.log('LOGIN DioException',
          error: e,
          stackTrace: st,
          name: 'login');
      dev.log('type: ${e.type}');
      dev.log('message: ${e.message}');
      dev.log('statusCode: ${e.response?.statusCode}');
      dev.log('responseData: ${e.response?.data}');

      String msg = 'Nepodarilo sa prihlásiť.';

      if (e.response?.statusCode == 401 || e.response?.statusCode == 422) {
        msg = 'Nesprávny email alebo heslo.';
      } else if (e.type == DioExceptionType.connectionTimeout ||
                 e.type == DioExceptionType.receiveTimeout ||
                 e.type == DioExceptionType.sendTimeout) {
        msg = 'Timeout spojenia na server.';
      } else if (e.type == DioExceptionType.connectionError) {
        msg = 'Nepodarilo sa pripojiť na server.';
      } else if (e.type == DioExceptionType.badCertificate) {
        msg = 'Problém s HTTPS certifikátom servera.';
      }

      if (mounted) {
        setState(() => _error = msg);
      }
    } catch (e, st) {
      dev.log('LOGIN unknown error', error: e, stackTrace: st);
      if (mounted) {
        setState(() => _error = 'Nepodarilo sa prihlásiť.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Prihlásenie',
      subtitle: 'Prihlás sa do PetTracker účtu',
      child: Column(
        children: [
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Heslo',
              prefixIcon: Icon(Icons.lock_outline),
            ),
          ),
          const SizedBox(height: 12),

          if (_error != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
            const SizedBox(height: 8),
          ],

          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _loading ? null : _doLogin,
              child: _loading
                  ? const SizedBox(
                      height: 18, 
                      width: 18, 
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)
                    )
                  : const Text('Prihlásiť sa'),
            ),
          ),

          // --- Pridané tlačidlo Zabudnuté heslo ---
          TextButton(
            onPressed: _loading ? null : _forgotPasswordDialog,
            child: const Text('Zabudnuté heslo?'),
          ),

          const SizedBox(height: 10),

          TextButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RegisterScreen()),
              );
            },
            child: const Text('Nemáš účet? Zaregistruj sa'),
          ),
        ],
      ),
    );
  }
}