import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

class PushNotifications {
  static Future<String?> initAndGetToken() async {
    final messaging = FirebaseMessaging.instance;

    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    final token = await messaging.getToken();

    if (kDebugMode) {
      // ignore: avoid_print
      print('FCM token: $token');
    }

    return token;
  }
}