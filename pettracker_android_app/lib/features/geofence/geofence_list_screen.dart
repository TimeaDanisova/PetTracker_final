import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';
import 'geofence_edit_screen.dart';

class GeofenceListScreen extends StatefulWidget {
  const GeofenceListScreen({
    super.key,
    required this.deviceId,
  });

  final int deviceId;

  @override
  State<GeofenceListScreen> createState() => _GeofenceListScreenState();
}

class _GeofenceListScreenState extends State<GeofenceListScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;

  List<Map<String, dynamic>> _geofences = [];

  Future<ApiClient> _api() async {
    const storage = FlutterSecureStorage();
    return ApiClient(AppConfig.baseUrl, storage);
  }

  @override
  void initState() {
    super.initState();
    _loadGeofences();
  }

  Future<void> _loadGeofences() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = await _api();
      final response = await api.dio.get('/devices/${widget.deviceId}/geofences');

      final data = response.data;
      final rawList = (data is Map && data['data'] is List) ? data['data'] as List : [];

      final parsed = rawList
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      if (!mounted) return;
      setState(() {
        _geofences = parsed;
        _loading = false;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _extractApiError(e);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Nepodarilo sa načítať geofence zóny.';
        _loading = false;
      });
    }
  }

  Future<void> _createGeofence() async {
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GeofenceEditScreen(
          deviceId: widget.deviceId,
        ),
      ),
    );

    if (result != null) {
      await _loadGeofences();
    }
  }

  Future<void> _editGeofence(Map<String, dynamic> geofence) async {
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GeofenceEditScreen(
          deviceId: widget.deviceId,
          geofenceId: _asInt(geofence['id']),
          initialName: geofence['name']?.toString(),
          initialDescription: geofence['description']?.toString(),
          initialIsActive: geofence['is_active'] == true,
          initialGeoJson: geofence['polygon'],
        ),
      ),
    );

    if (result != null) {
      await _loadGeofences();
    }
  }

  Future<void> _activateGeofence(Map<String, dynamic> geofence) async {
    final geofenceId = _asInt(geofence['id']);
    if (geofenceId == null) return;

    setState(() => _busy = true);

    try {
      final api = await _api();
      await api.dio.post(
        '/devices/${widget.deviceId}/geofences/$geofenceId/activate',
      );

      if (!mounted) return;
      _showSnack('Geofence bol aktivovaný.');
      await _loadGeofences();
    } on DioException catch (e) {
      _showSnack(_extractApiError(e));
    } catch (_) {
      _showSnack('Aktivácia geofence zlyhala.');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _deleteGeofence(Map<String, dynamic> geofence) async {
    final geofenceId = _asInt(geofence['id']);
    if (geofenceId == null) return;

    final name = geofence['name']?.toString() ?? 'Bez názvu';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (diagCtx) => AlertDialog(
        title: const Text('Odstrániť geofence?'),
        content: Text('Naozaj chceš odstrániť geofence "$name"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(diagCtx, false),
            child: const Text('Nie'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(diagCtx, true),
            child: const Text('Áno'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _busy = true);

    try {
      final api = await _api();
      await api.dio.delete(
        '/devices/${widget.deviceId}/geofences/$geofenceId',
      );

      if (!mounted) return;
      _showSnack('Geofence bol odstránený.');
      await _loadGeofences();
    } on DioException catch (e) {
      _showSnack(_extractApiError(e));
    } catch (_) {
      _showSnack('Mazanie geofence zlyhalo.');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  int _countPoints(Map<String, dynamic> geofence) {
    try {
      final polygon = geofence['polygon'];
      if (polygon is! Map) return 0;

      final coords = polygon['coordinates'];
      if (coords is! List || coords.isEmpty) return 0;

      final ring = coords.first;
      if (ring is! List) return 0;

      if (ring.length >= 2) {
        final first = ring.first;
        final last = ring.last;
        if (first is List &&
            last is List &&
            first.length >= 2 &&
            last.length >= 2 &&
            first[0] == last[0] &&
            first[1] == last[1]) {
          return ring.length - 1;
        }
      }

      return ring.length;
    } catch (_) {
      return 0;
    }
  }

  int? _asInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }

  String _extractApiError(DioException e) {
    final data = e.response?.data;

    if (data is Map) {
      final errors = data['errors'];
      if (errors is Map) {
        for (final value in errors.values) {
          if (value is List && value.isNotEmpty) {
            return value.first.toString();
          }
          if (value is String && value.trim().isNotEmpty) {
            return value;
          }
        }
      }

      final message = data['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message;
      }
    }

    return 'Operácia zlyhala.';
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loadGeofences,
                child: const Text('Skúsiť znova'),
              ),
            ],
          ),
        ),
      );
    }

    if (_geofences.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_off_outlined, size: 64),
              const SizedBox(height: 12),
              const Text(
                'Zatiaľ nemáš vytvorený žiadny geofence.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _createGeofence,
                icon: const Icon(Icons.add),
                label: const Text('Vytvoriť geofence'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadGeofences,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
        itemCount: _geofences.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final geofence = _geofences[index];
          final name = geofence['name']?.toString() ?? 'Bez názvu';
          final description = geofence['description']?.toString();
          final isActive = geofence['is_active'] == true;
          final pointsCount = _countPoints(geofence);

          return Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isActive)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'AKTÍVNY',
                            style: TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (description != null && description.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        description,
                        style: TextStyle(
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ),
                  Text(
                    'Počet bodov: $pointsCount',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => _editGeofence(geofence),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Upraviť'),
                      ),
                      if (!isActive)
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _activateGeofence(geofence),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Aktivovať'),
                        ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => _deleteGeofence(geofence),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Zmazať'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Geofence zóny'),
        actions: [
          IconButton(
            tooltip: 'Obnoviť',
            onPressed: _loading || _busy ? null : _loadGeofences,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Stack(
        children: [
          _buildBody(),
          if (_busy)
            Container(
              color: Colors.black.withOpacity(0.05),
              child: const Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _createGeofence,
        icon: const Icon(Icons.add),
        label: const Text('Nový'),
      ),
    );
  }
}