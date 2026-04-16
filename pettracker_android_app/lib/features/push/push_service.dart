import '../../core/api_client.dart';

class PushService {
  PushService(this.api);
  final ApiClient api;

  Future<void> registerToken(String token) async {
    await api.dio.post('/push-tokens', data: {
      'token': token,
      'platform': 'android',
      'device_name': 'mobile',
    });
  }
}