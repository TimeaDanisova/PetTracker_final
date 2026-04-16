import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/api_client.dart';

class AuthService {
  AuthService(this.api);

  final ApiClient api;

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _tokenKey = 'token';

  Future<String> login({
    required String email,
    required String password,
  }) async {
    final res = await api.dio.post('/login', data: {
      'email': email,
      'password': password,
    });

    return res.data['token'] as String;
  }

  Future<String> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final res = await api.dio.post('/register', data: {
      'name': name,
      'email': email,
      'password': password,
    });

    return res.data['token'] as String;
  }

  Future<void> saveToken(String token) async {
    await _storage.write(key: _tokenKey, value: token);
  }

  Future<String?> getSavedToken() async {
    return _storage.read(key: _tokenKey);
  }

  Future<void> clearSavedToken() async {
    await _storage.delete(key: _tokenKey);
  }

  Future<bool> hasToken() async {
    final token = await getSavedToken();
    return token != null && token.isNotEmpty;
  }

  Future<bool> hasValidSession() async {
    final token = await getSavedToken();
    if (token == null || token.isEmpty) {
      return false;
    }

    try {
      await api.dio.get('/me');
      return true;
    } on DioException catch (e) {
      final code = e.response?.statusCode;

      if (code == 401 || code == 403) {
        await clearSavedToken();
        return false;
      }

      return true;
    } catch (_) {
      return true;
    }
  }

  Future<void> logout() async {
    try {
      await api.dio.post('/logout');
    } catch (_) {
    }

    await clearSavedToken();
  }
}