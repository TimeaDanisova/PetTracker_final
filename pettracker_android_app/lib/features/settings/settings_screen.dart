import 'dart:developer' as dev;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';
import '../geofence/geofence_list_screen.dart';
import '../sharing/share_management_screen.dart';
import '../auth/login_screen.dart';
import '../auth/auth_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.deviceId,
    required this.onViewerLeft,
    required this.onDeleted,
  });

  final int? deviceId;
  final VoidCallback onViewerLeft;
  final Function(int id) onDeleted;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const int _gpsSliderMin = 5;
  static const int _gpsSliderMax = 600; // 10 min on slider

  bool _loading = false;
  bool _savingGps = false;
  String? _error;

  Map<String, dynamic>? _device;
  Map<String, dynamic>? _settings;

  final _nameCtrl = TextEditingController();
  double _gpsDraftInterval = 20;

  Map<String, dynamic> _unwrap(dynamic d) {
    if (d is! Map<String, dynamic>) return {};

    final topRole = d['my_role'] ?? d['role'];

    Map<String, dynamic> result;
    if (d['device'] is Map<String, dynamic>) {
      result = Map<String, dynamic>.from(d['device']);
    } else if (d['data'] is Map<String, dynamic>) {
      final inner = d['data'] as Map<String, dynamic>;
      if (inner['device'] is Map<String, dynamic>) {
        result = Map<String, dynamic>.from(inner['device']);
      } else {
        result = Map<String, dynamic>.from(inner);
      }
    } else {
      result = Map<String, dynamic>.from(d);
    }

    if (result['my_role'] == null && topRole != null) {
      result['my_role'] = topRole;
    }
    return result;
  }

  Map<String, dynamic> _unwrapSettings(dynamic d) {
    if (d is! Map) return {};

    final map = Map<String, dynamic>.from(d);

    if (map['settings'] is Map) {
      return Map<String, dynamic>.from(map['settings'] as Map);
    }

    if (map['data'] is Map) {
      final inner = Map<String, dynamic>.from(map['data'] as Map);
      if (inner['settings'] is Map) {
        return Map<String, dynamic>.from(inner['settings'] as Map);
      }
      return inner;
    }

    return map;
  }

  Future<ApiClient> _api() async {
    const storage = FlutterSecureStorage();
    return ApiClient(AppConfig.baseUrl, storage);
  }

  Future<void> _load() async {
    final id = widget.deviceId;
    if (id == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = await _api();

      final deviceRes = await api.dio.get('/devices/$id');
      final settingsRes = await api.dio.get('/devices/$id/settings');

      final deviceObj = _unwrap(deviceRes.data);
      final settingsObj = _unwrapSettings(settingsRes.data);
      final gpsInterval =
          (settingsObj['gps_poll_interval_seconds'] as num?)?.toInt() ?? 20;

      if (mounted) {
        setState(() {
          _device = deviceObj;
          _settings = settingsObj;
          _nameCtrl.text = (_device?['name'] ?? '').toString().trim();
          _gpsDraftInterval = gpsInterval.toDouble();
          _loading = false;
        });
      }
    } catch (e) {
      dev.log('Chyba pri načítaní: $e', name: 'settings', error: e);
      if (mounted) {
        setState(() {
          _error = 'Nepodarilo sa načítať nastavenia.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveName() async {
    final id = widget.deviceId;
    if (id == null) return;

    try {
      final api = await _api();
      await api.dio.patch('/devices/$id', data: {
        'name': _nameCtrl.text.trim().isEmpty ? null : _nameCtrl.text.trim(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Názov uložený.')),
      );
      _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nepodarilo sa uložiť názov.')),
      );
    }
  }

  Future<void> _setGpsInterval(int sec) async {
    final id = widget.deviceId;
    if (id == null || _savingGps) return;

    final previous =
        (_settings?['gps_poll_interval_seconds'] as num?)?.toInt() ?? 20;

    setState(() {
      _savingGps = true;
      _gpsDraftInterval = sec.toDouble();
    });

    try {
      final api = await _api();
      final res = await api.dio.patch(
        '/devices/$id/settings',
        data: {
          'gps_poll_interval_seconds': sec,
        },
      );

      if (!mounted) return;

      final newSettings = _unwrapSettings(res.data);
      final savedInterval =
          (newSettings['gps_poll_interval_seconds'] as num?)?.toInt() ?? sec;

      setState(() {
        _settings = newSettings;
        _gpsDraftInterval = savedInterval.toDouble();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('GPS interval bol uložený na $savedInterval s.')),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _gpsDraftInterval = previous.toDouble();
      });

      String msg = 'Nepodarilo sa uložiť GPS interval.';
      if (e is DioException && e.response?.statusCode == 403) {
        msg = 'Nemáš právo meniť nastavenia (viewer).';
      } else if (e is DioException && e.response?.statusCode == 422) {
        msg = 'Neplatná hodnota. Povolený rozsah je 5 až 86400 sekúnd.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    } finally {
      if (mounted) {
        setState(() {
          _savingGps = false;
        });
      }
    }
  }

  Future<void> _editGpsIntervalDialog() async {
    if (_savingGps) return;

    final controller = TextEditingController(
      text: _gpsDraftInterval.round().toString(),
    );

    final result = await showDialog<int>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('GPS interval'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
            ],
            decoration: const InputDecoration(
              labelText: 'Sekundy',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Zrušiť'),
            ),
            FilledButton(
              onPressed: () {
                final value = int.tryParse(controller.text.trim());
                if (value == null || value < 5 || value > 86400) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Zadaj číslo od 5 do 86400.'),
                    ),
                  );
                  return;
                }
                Navigator.pop(context, value);
              },
              child: const Text('Uložiť'),
            ),
          ],
        );
      },
    );

    if (result != null) {
      await _setGpsInterval(result);
    }
  }

  Future<void> _toggleGeofence(bool enabled) async {
    final id = widget.deviceId;
    if (id == null) return;

    final myRole = (_device?['my_role'] ?? _device?['role'])?.toString();
    final canManageGeofence = myRole == 'owner' || myRole == 'editor';

    if (!canManageGeofence) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Geofence môže meniť iba owner alebo editor.'),
        ),
      );
      return;
    }

    final oldValue = (_settings?['geofence_enabled'] == true);

    setState(() {
      _settings = {
        ...?_settings,
        'geofence_enabled': enabled,
      };
    });

    try {
      final api = await _api();
      final res = await api.dio.patch(
        '/devices/$id/settings',
        data: {
          'geofence_enabled': enabled,
        },
      );

      if (!mounted) return;

      setState(() {
        _settings = _unwrapSettings(res.data);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enabled ? 'Geofence bolo zapnuté.' : 'Geofence bolo vypnuté.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _settings = {
            ...?_settings,
            'geofence_enabled': oldValue,
          };
        });
      }

      String msg = 'Nepodarilo sa zmeniť geofence.';
      if (e is DioException && e.response?.statusCode == 403) {
        msg = 'Nemáš právo meniť geofence.';
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    }
  }

  Future<void> _logout() async {
    const storage = FlutterSecureStorage();
    final api = await _api();
    final auth = AuthService(api);

    try {
      await auth.logout();
    } catch (_) {}

    await storage.delete(key: 'token');

    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _leaveDevice() async {
    final id = widget.deviceId;
    if (id == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Odísť zo zdieľania?'),
        content: const Text('Tento obojok sa odstráni z vášho zoznamu.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Nie'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Odísť'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      final api = await _api();
      await api.dio.delete('/devices/$id/leave');

      if (!mounted) return;

      widget.onViewerLeft();

      if (Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nepodarilo sa odísť zo zdieľania.')),
      );
    }
  }

  Future<void> _deleteDevice() async {
    final id = widget.deviceId;
    if (id == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Odstrániť obojok?'),
        content: const Text(
          'Toto odstráni obojok aj históriu polohy. Tento krok sa nedá vrátiť späť.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Zrušiť'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Odstrániť'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      final api = await _api();
      await api.dio.delete('/devices/$id');

      if (!mounted) return;

      widget.onDeleted(id);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Obojok bol úspešne odstránený.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nepodarilo sa odstrániť obojok.')),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deviceId != widget.deviceId) _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.deviceId == null) {
      return const Scaffold(body: Center(child: Text('Vyber obojok.')));
    }

    if (_loading && _device == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Nastavenia')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final myRole = (_device?['my_role'] ?? _device?['role'])?.toString();
    final isOwner = myRole == 'owner';
    final isEditor = myRole == 'editor';

    final canEdit = isOwner || isEditor;
    final canManageGeofence = isOwner || isEditor;

    final rawName = (_device?['name'] ?? '').toString().trim();
    final deviceName =
        (rawName.isEmpty || rawName == 'Obojok') ? 'Obojok' : rawName;

    final geofenceEnabled = (_settings?['geofence_enabled'] == true);
    final gpsInterval =
        (_settings?['gps_poll_interval_seconds'] as num?)?.toInt() ?? 20;

    final sliderValue = _gpsDraftInterval.clamp(
      _gpsSliderMin.toDouble(),
      _gpsSliderMax.toDouble(),
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nastavenia',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              deviceName,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _error != null
          ? Center(
              child: ElevatedButton(
                onPressed: _load,
                child: const Text('Skúsiť znova'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _card(
                  title: 'Názov obojka',
                  child: Column(
                    children: [
                      TextField(
                        controller: _nameCtrl,
                        enabled: canEdit,
                        decoration: const InputDecoration(
                          labelText: 'Názov',
                          prefixIcon: Icon(Icons.label_outline),
                        ),
                      ),
                      if (canEdit) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _loading ? null : _saveName,
                            child: const Text('Uložiť názov'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _card(
                  title: 'GPS interval',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              canEdit
                                  ? 'Potiahni slider alebo ťukni na číslo pre presnú hodnotu.'
                                  : 'Aktuálny interval obnovy GPS.',
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          InkWell(
                            onTap: canEdit ? _editGpsIntervalDialog : null,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${_gpsDraftInterval.round()} s',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if (canEdit)
                                    const Text(
                                      'Ťukni pre úpravu',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.black54,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Slider(
                        min: _gpsSliderMin.toDouble(),
                        max: _gpsSliderMax.toDouble(),
                        divisions: (_gpsSliderMax - _gpsSliderMin) ~/ 5,
                        value: sliderValue,
                        label: '${sliderValue.round()} s',
                        onChanged: canEdit && !_savingGps
                            ? (value) {
                                final snapped =
                                    ((value / 5).round() * 5).toDouble();
                                setState(() {
                                  _gpsDraftInterval = snapped.clamp(
                                    _gpsSliderMin.toDouble(),
                                    _gpsSliderMax.toDouble(),
                                  );
                                });
                              }
                            : null,
                        onChangeEnd: canEdit && !_savingGps
                            ? (value) {
                                final snapped = (value / 5).round() * 5;
                                _setGpsInterval(snapped);
                              }
                            : null,
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: const [
                          Text(
                            '5 s',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                          Text(
                            '10 min',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                      if (gpsInterval > _gpsSliderMax) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Uložená hodnota je $gpsInterval s. Slider je skrátený na bežný rozsah do 10 min, ale po ťuknutí na číslo môžeš zadať aj vyššiu hodnotu.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                      if (_savingGps) ...[
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _card(
                  title: 'Geofence',
                  child: Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Zapnuté'),
                        subtitle: !canManageGeofence
                            ? const Text(
                                'Len owner alebo editor môže meniť geofence.',
                              )
                            : null,
                        value: geofenceEnabled,
                        onChanged: canManageGeofence
                            ? (v) => _toggleGeofence(v)
                            : null,
                      ),
                      ListTile(
                        enabled: canManageGeofence && widget.deviceId != null,
                        leading: Icon(
                          canManageGeofence
                              ? Icons.shield_outlined
                              : Icons.lock_outline,
                        ),
                        title: const Text('Geofence zóny'),
                        subtitle: Text(
                          canManageGeofence
                              ? 'Správa zón pre toto zariadenie'
                              : 'Len owner alebo editor môže spravovať zóny',
                        ),
                        trailing: Icon(
                          canManageGeofence
                              ? Icons.chevron_right
                              : Icons.lock_outline,
                        ),
                        onTap: (canManageGeofence && widget.deviceId != null)
                            ? () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => GeofenceListScreen(
                                      deviceId: widget.deviceId!,
                                    ),
                                  ),
                                );
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (isOwner)
                  _card(
                    title: 'Zdieľanie',
                    child: _btn(
                      'Spravovať zdieľanie',
                      Icons.group_outlined,
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ShareManagementScreen(
                              deviceId: widget.deviceId!,
                              deviceName: deviceName,
                              onViewerLeft: widget.onViewerLeft,
                            ),
                          ),
                        );
                      },
                    ),
                  )
                else
                  _card(
                    title: 'Zdieľanie',
                    child: _btn(
                      'Odísť zo zdieľania',
                      Icons.exit_to_app,
                      _leaveDevice,
                      isRed: true,
                    ),
                  ),
                const SizedBox(height: 12),
                if (isOwner)
                  _card(
                    title: 'Správa obojka',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Odstránenie obojka je nevratné a vymaže všetky dáta.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _btn(
                          'Odstrániť obojok',
                          Icons.delete_outline,
                          _deleteDevice,
                          isRed: true,
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                _card(
                  title: 'Účet',
                  child: _btn(
                    'Odhlásiť sa',
                    Icons.logout,
                    _logout,
                    isRed: true,
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
    );
  }

  Widget _btn(
    String text,
    IconData icon,
    VoidCallback? onTap, {
    bool isRed = false,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: OutlinedButton.icon(
        style: isRed
            ? OutlinedButton.styleFrom(foregroundColor: Colors.red)
            : null,
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(text),
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(blurRadius: 12, color: Color(0x14000000)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}