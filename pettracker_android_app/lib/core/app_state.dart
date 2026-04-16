import 'package:flutter/foundation.dart';

class AppState extends ChangeNotifier {
  int? selectedDeviceId;

  void selectDevice(int id) {
    selectedDeviceId = id;
    notifyListeners();
  }
}
