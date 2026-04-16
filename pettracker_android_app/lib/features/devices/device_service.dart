import '../../core/api_client.dart';

class DeviceService {
  DeviceService(this.api);
  final ApiClient api;

  Future<void> activateByQr({required String qrCode, String? name}) async {
    await api.dio.post('/devices/activate', data: {
      'qr_code': qrCode,
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
    });
  }
}