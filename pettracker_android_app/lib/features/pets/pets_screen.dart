import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/api_client.dart';
import '../../core/app_config.dart';
import '../qr/qr_scan_screen.dart';
import '../devices/device_service.dart';
import '../account/account_screen.dart';

class PetsScreen extends StatefulWidget {
  const PetsScreen({
    super.key,
    this.selectedDeviceId,
    required this.onSelectDevice,
  });

  final int? selectedDeviceId;
  final void Function(int deviceId) onSelectDevice;

  @override
  State<PetsScreen> createState() => _PetsScreenState();
}

class _PetsScreenState extends State<PetsScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _devices = [];

  Future<void> _load() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      const storage = FlutterSecureStorage();
      final api = ApiClient(AppConfig.baseUrl, storage);

      final res = await api.dio.get('/devices');

      if (mounted) {
        setState(() {
          _devices = res.data as List<dynamic>;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Nepodarilo sa načítať obojky.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<String?> _askName(BuildContext context) async {
    final c = TextEditingController();
    return showDialog<String?>(
      context: context,
      barrierDismissible: false,
      builder: (diagCtx) => AlertDialog(
        title: const Text('Názov obojka'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Zadaj meno'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(diagCtx, null),
            child: const Text('Preskočiť'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(diagCtx, c.text.trim()),
            child: const Text('Uložiť'),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _devices.cast<Map<String, dynamic>?>().firstWhere(
          (c) => c?['id'] == widget.selectedDeviceId,
          orElse: () => null,
        );
    final selectedName = selected?['name']?.toString();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Moje zvieratá',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              selectedName != null
                  ? 'Vybraný obojok: $selectedName'
                  : 'Označ obojok, ktorý chceš sledovať',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black54,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AccountScreen()),
              );
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _devices.isEmpty
                  ? const Center(child: Text('Zatiaľ nemáte žiadne obojky.'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: _devices.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final c = _devices[i] as Map<String, dynamic>;
                        final id = c['id'] as int;
                        final name = (c['name'] ?? 'Bez mena').toString();
                        final lastSeen = c['last_seen_at'] as String?;
                        final online = _isOnline(lastSeen);
                        final isSelected = widget.selectedDeviceId == id;

                        final role =
                            (c['my_role'] ?? c['role'] ?? 'owner').toString();

                        final batteryPercentage =
                            _parseBatteryPercentage(c['battery_percentage']);
                        final batteryText =
                            _batteryStatusText(batteryPercentage);

                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => widget.onSelectDevice(id),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFFB39DDB)
                                    : Colors.transparent,
                                width: 2,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                  color: Color(0x14000000),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: isSelected
                                      ? const Color(0xFFB39DDB).withValues(alpha: 0.2)
                                      : null,
                                  child: Icon(
                                    Icons.pets,
                                    color: isSelected
                                        ? const Color(0xFF7E57C2)
                                        : null,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        online ? 'Online' : 'Offline',
                                        style: TextStyle(
                                          color: online
                                              ? Colors.green
                                              : Colors.grey,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Batéria: $batteryText',
                                        style: TextStyle(
                                          color: _batteryTextColor(
                                            batteryPercentage,
                                          ),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (role != 'owner')
                                  Container(
                                    margin: const EdgeInsets.only(right: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEDE9FE),
                                      borderRadius:
                                          BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      role == 'editor'
                                          ? 'Editor'
                                          : 'Zdieľané',
                                      style: const TextStyle(
                                        color: Color(0xFF6D28D9),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                if (isSelected)
                                  const Icon(
                                    Icons.check_circle,
                                    color: Color(0xFFB39DDB),
                                  )
                                else
                                  const Icon(
                                    Icons.chevron_right,
                                    color: Colors.black12,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final qr = await Navigator.of(context).push<String>(
            MaterialPageRoute(builder: (_) => const QrScanScreen()),
          );
          if (qr == null || qr.isEmpty) return;

          if (!context.mounted) return;
          final name = await _askName(context);

          try {
            if (!context.mounted) return;
            const storage = FlutterSecureStorage();
            final api = ApiClient(AppConfig.baseUrl, storage);
            final deviceService = DeviceService(api);

            await deviceService.activateByQr(qrCode: qr, name: name);
            await _load();

            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Obojok ${name ?? ""} bol pridaný.')),
            );
          } catch (_) {
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Aktivácia sa nepodarila.')),
            );
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Pridať obojok'),
      ),
    );
  }

  bool _isOnline(String? lastSeenIso) {
    if (lastSeenIso == null) return false;
    final dt = DateTime.tryParse(lastSeenIso);
    if (dt == null) return false;
    final diff = DateTime.now().toUtc().difference(dt.toUtc());
    return diff.inMinutes < 3;
  }

  int? _parseBatteryPercentage(dynamic value) {
    if (value == null) return null;

    if (value is int) return value;
    if (value is double) return value.round();

    final str = value.toString().trim();
    final numValue = double.tryParse(str);
    if (numValue == null) return null;

    return numValue.round();
  }

  String _batteryStatusText(int? percentage) {
    if (percentage == null) return 'Neznáme';
    if (percentage < 0) return 'Nabíja sa';
    return '$percentage %';
  }

  Color _batteryTextColor(int? percentage) {
    if (percentage == null) return Colors.grey;
    if (percentage < 0) return Colors.blue;
    if (percentage <= 20) return Colors.red;
    if (percentage <= 50) return Colors.orange;
    return Colors.black87;
  }
}