import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';

class GeofenceEditScreen extends StatefulWidget {
  const GeofenceEditScreen({
    super.key,
    required this.deviceId,
    this.geofenceId,
    this.initialName,
    this.initialDescription,
    this.initialIsActive = true,
    this.initialGeoJson,
  });

  final int deviceId;
  final int? geofenceId;
  final String? initialName;
  final String? initialDescription;
  final bool initialIsActive;
  final dynamic initialGeoJson;

  bool get isEditing => geofenceId != null;

  @override
  State<GeofenceEditScreen> createState() => _GeofenceEditScreenState();
}

class _GeofenceEditScreenState extends State<GeofenceEditScreen> {
  final List<LatLng> _points = [];
  final _nameCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();

  bool _saving = false;
  bool _isActive = true;

  GoogleMapController? _map;
  bool _satellite = false;
  bool _deleteMode = false;
  bool _pendingFit = false;
  bool _mapReady = false;
  bool _didAutoCenter = false;
  bool _locationGranted = false;
  bool _initialPositionReady = false;

  LatLng? _deviceLastPosition;

  static const int minPoints = 3;
  static const int maxPoints = 20;

  @override
  void initState() {
    super.initState();

    _nameCtrl.text = widget.initialName ?? '';
    _descriptionCtrl.text = widget.initialDescription ?? '';
    _isActive = widget.initialIsActive;

    _loadInitialPolygon();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prepareInitialPosition();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _prepareInitialPosition() async {
    await _initLocationState();
    await _loadDeviceLastPosition();

    if (!mounted) return;

    setState(() {
      _initialPositionReady = true;
    });

    if (_mapReady && _points.isEmpty && !_didAutoCenter) {
      _didAutoCenter = true;
      await _goInitialPosition();
    }
  }

  Future<void> _initLocationState() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }

      final granted = perm == LocationPermission.always ||
          perm == LocationPermission.whileInUse;

      if (!mounted) return;
      setState(() => _locationGranted = granted);
    } catch (_) {
      // necháme false
    }
  }

  Future<void> _loadDeviceLastPosition() async {
    try {
      final api = await _api();
      final response = await api.dio.get(
        '/devices/${widget.deviceId}/locations/latest',
      );

      final data = response.data;
      if (data is! Map) return;

      final latest = data['latest'];
      if (latest == null || latest is! Map) return;

      final location = Map<String, dynamic>.from(latest);

      final lat = _toDouble(location['latitude']);
      final lng = _toDouble(location['longitude']);

      if (lat == null || lng == null) return;

      if (!mounted) return;
      setState(() {
        _deviceLastPosition = LatLng(lat, lng);
      });

      debugPrint('Loaded device last position: $lat, $lng');
    } on DioException catch (e) {
      debugPrint(
        'Failed loading device last position: '
        '${e.response?.statusCode} ${e.response?.data}',
      );
    } catch (e) {
      debugPrint('Failed loading device last position: $e');
    }
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  void _loadInitialPolygon() {
    final gj = widget.initialGeoJson;
    if (gj == null) return;

    try {
      final geoData = (gj is String) ? jsonDecode(gj) : gj;
      final coords = geoData['coordinates'] as List;
      final ring = coords.first as List;

      for (final p in ring) {
        final lng = (p[0] as num).toDouble();
        final lat = (p[1] as num).toDouble();
        _points.add(LatLng(lat, lng));
      }

      if (_points.length >= 2) {
        final first = _points.first;
        final last = _points.last;
        if (first.latitude == last.latitude &&
            first.longitude == last.longitude) {
          _points.removeLast();
        }
      }

      if (_points.isNotEmpty) {
        _pendingFit = true;
      }
    } catch (_) {}
  }

  Future<void> _fitPolygonSafe() async {
    if (_map == null || _points.isEmpty) return;

    if (_points.length == 1) {
      await _map!.animateCamera(
        CameraUpdate.newLatLngZoom(_points.first, 17),
      );
      return;
    }

    double minLat = _points.first.latitude;
    double maxLat = _points.first.latitude;
    double minLng = _points.first.longitude;
    double maxLng = _points.first.longitude;

    for (final p in _points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }

    final sameLat = (maxLat - minLat).abs() < 0.00001;
    final sameLng = (maxLng - minLng).abs() < 0.00001;

    if (sameLat && sameLng) {
      await _map!.animateCamera(
        CameraUpdate.newLatLngZoom(_points.first, 17),
      );
      return;
    }

    final bounds = LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );

    await _map!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 80));
  }

  Future<void> _goInitialPosition() async {
    if (_map == null) return;

    if (_deviceLastPosition != null) {
      await _map!.animateCamera(
        CameraUpdate.newLatLngZoom(_deviceLastPosition!, 17),
      );
      return;
    }

    await _goMyLocation();
  }

  Future<void> _goMyLocation() async {
    if (_map == null) return;

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showSnack('Lokalizačné služby sú vypnuté.');
        return;
      }

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }

      final granted = perm == LocationPermission.always ||
          perm == LocationPermission.whileInUse;

      if (!granted) {
        if (!mounted) return;
        setState(() => _locationGranted = false);
        _showSnack('Povolenie polohy je vypnuté.');
        return;
      }

      if (mounted && !_locationGranted) {
        setState(() => _locationGranted = true);
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
          ),
        ).timeout(const Duration(seconds: 8));
      } on TimeoutException {
        pos = await Geolocator.getLastKnownPosition();
      }

      if (pos == null) {
        _showSnack('Nepodarilo sa získať polohu.');
        return;
      }

      await _map!.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(pos.latitude, pos.longitude),
          17,
        ),
      );
    } catch (_) {
      _showSnack('Nepodarilo sa získať polohu.');
    }
  }

  Future<ApiClient> _api() async {
    const storage = FlutterSecureStorage();
    return ApiClient(AppConfig.baseUrl, storage);
  }

  void _addPoint(LatLng p) {
    if (_deleteMode) return;

    if (_points.length >= maxPoints) {
      _showSnack('Maximálne 20 bodov.');
      return;
    }

    setState(() => _points.add(p));
  }

  Future<void> _removePointConfirm(int index) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (diagCtx) => AlertDialog(
        title: const Text('Odstrániť bod?'),
        content: const Text('Chceš odstrániť tento bod z polygonu?'),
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

    if (ok == true && mounted) {
      setState(() => _points.removeAt(index));
    }
  }

  void _undo() {
    if (_points.isEmpty) return;
    setState(() => _points.removeLast());
  }

  void _clear() {
    setState(() => _points.clear());
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final description = _descriptionCtrl.text.trim();

    if (name.isEmpty) {
      _showSnack('Zadaj názov geofence.');
      return;
    }

    if (_points.length < minPoints) {
      _showSnack('Polygon musí mať aspoň 3 body.');
      return;
    }

    setState(() => _saving = true);

    try {
      final api = await _api();

      final ring = _points.map((p) => [p.longitude, p.latitude]).toList();
      ring.add([_points.first.longitude, _points.first.latitude]);

      final geoJson = {
        'type': 'Polygon',
        'coordinates': [ring],
      };

      final payload = {
        'name': name,
        'description': description.isEmpty ? null : description,
        'polygon': geoJson,
        'is_active': _isActive,
      };

      final Response response;
      if (widget.isEditing) {
        response = await api.dio.patch(
          '/devices/${widget.deviceId}/geofences/${widget.geofenceId}',
          data: payload,
        );
      } else {
        response = await api.dio.post(
          '/devices/${widget.deviceId}/geofences',
          data: payload,
        );
      }

      final data = response.data;
      final saved = (data is Map && data['data'] is Map)
          ? Map<String, dynamic>.from(data['data'] as Map)
          : null;

      if (!mounted) return;
      Navigator.of(context).pop(saved ?? true);
    } on DioException catch (e) {
      _showSnack(_extractApiError(e));
    } catch (_) {
      _showSnack('Uloženie zóny sa nepodarilo.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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

    return 'Uloženie zóny sa nepodarilo.';
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _showHelp() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Ako upraviť zónu',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 12),
                _HelpRow(
                  icon: Icons.touch_app,
                  text: 'Ťukni do mapy – pridáš bod polygonu',
                ),
                _HelpRow(
                  icon: Icons.open_with,
                  text: 'Potiahni bod – presunieš ho na správne miesto',
                ),
                _HelpRow(
                  icon: Icons.layers_outlined,
                  text: 'Vrstvy – prepneš satelitné/štandardné zobrazenie',
                ),
                _HelpRow(
                  icon: Icons.my_location,
                  text: 'Moja poloha – vycentruje mapu na tvoju aktuálnu polohu',
                ),
                _HelpRow(
                  icon: Icons.delete_outline,
                  text: 'Zapni režim mazania – potom ťukni na bod',
                ),
                SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPolygon = _points.length >= 3;

    final initial = _points.isNotEmpty
        ? _points.last
        : (_deviceLastPosition ?? const LatLng(48.1486, 17.1077));

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Upraviť geofence' : 'Nový geofence'),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: 'Pomoc',
            onPressed: _showHelp,
          ),
          IconButton(
            tooltip: 'Satelit',
            icon: Icon(_satellite ? Icons.layers : Icons.layers_outlined),
            onPressed: () => setState(() => _satellite = !_satellite),
          ),
          IconButton(
            tooltip: 'Moja poloha',
            icon: const Icon(Icons.my_location),
            onPressed: _goInitialPosition,
          ),
          IconButton(
            tooltip: _deleteMode ? 'Ukončiť mazanie' : 'Mazanie bodov',
            icon: Icon(_deleteMode ? Icons.delete : Icons.delete_outline),
            onPressed: () => setState(() => _deleteMode = !_deleteMode),
          ),
          IconButton(
            tooltip: 'Späť',
            icon: const Icon(Icons.undo),
            onPressed: _undo,
          ),
          IconButton(
            tooltip: 'Vymazať všetko',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _clear,
          ),
        ],
      ),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: initial,
              zoom: 17,
            ),
            onMapCreated: (c) {
              _map = c;
              _mapReady = true;

              WidgetsBinding.instance.addPostFrameCallback((_) async {
                await Future.delayed(const Duration(milliseconds: 150));

                if (!mounted) return;

                if (_pendingFit && _points.isNotEmpty) {
                  await _fitPolygonSafe();
                  _pendingFit = false;
                } else if (_points.isEmpty &&
                    _initialPositionReady &&
                    !_didAutoCenter) {
                  _didAutoCenter = true;
                  await _goInitialPosition();
                }
              });
            },
            mapType: _satellite ? MapType.satellite : MapType.normal,
            myLocationEnabled: _locationGranted,
            myLocationButtonEnabled: false,
            onTap: _addPoint,
            markers: {
              for (int i = 0; i < _points.length; i++)
                Marker(
                  markerId: MarkerId('p$i'),
                  position: _points[i],
                  draggable: true,
                  onDragEnd: (newPos) {
                    setState(() => _points[i] = newPos);
                  },
                  onTap: () {
                    if (_deleteMode) _removePointConfirm(i);
                  },
                ),
            },
            polygons: {
              if (hasPolygon)
                Polygon(
                  polygonId: const PolygonId('geofence'),
                  points: _points,
                  strokeWidth: 3,
                  fillColor: const Color(0x333B82F6),
                  strokeColor: const Color(0xFF3B82F6),
                ),
            },
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding: EdgeInsets.fromLTRB(
                  12,
                  12,
                  12,
                  bottomInset > 0 ? 12 : 12,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: screenHeight * 0.42,
                  ),
                  child: _panel(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel() {
    return Material(
      elevation: 10,
      borderRadius: BorderRadius.circular(16),
      color: Colors.white,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameCtrl,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Názov geofence',
                hintText: 'Napr. Domov',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descriptionCtrl,
              minLines: 1,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Popis (voliteľné)',
                hintText: 'Napr. Hlavná bezpečná zóna',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              value: _isActive,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _isActive = value),
              contentPadding: EdgeInsets.zero,
              title: const Text('Nastaviť ako aktívny geofence'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _deleteMode
                    ? 'Režim mazania: ťukni na bod pre odstránenie.\nBody: ${_points.length}/20 • Min 3'
                    : 'Ťukni do mapy pre pridanie bodu.\nPotiahni bod pre presun. Body: ${_points.length}/20 • Min 3',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.isEditing
                            ? 'Uložiť zmeny'
                            : 'Vytvoriť geofence',
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HelpRow extends StatelessWidget {
  const _HelpRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 24, color: Colors.blueAccent),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}