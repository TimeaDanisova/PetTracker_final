import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.deviceId,
    required this.onGoActivity,
    required this.onGoSettings,
  });

  final int? deviceId;
  final VoidCallback onGoActivity;
  final VoidCallback onGoSettings;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  bool loading = false;
  Map<String, dynamic>? device;

  GoogleMapController? _mapController;

  List<LatLng> _historyPoints = [];
  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};

  Timer? _refreshTimer;
  bool _requestInFlight = false;
  bool _hasInitialCameraFit = false;

  bool _followDevice = false;

  @override
  void initState() {
    super.initState();
    loadDevice(showLoading: true, fitMap: true);
    _startAutoRefresh();
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.deviceId != widget.deviceId) {
      _refreshTimer?.cancel();
      _hasInitialCameraFit = false;

      if (widget.deviceId == null) {
        setState(() {
          loading = false;
          device = null;
          _historyPoints = [];
          _markers = {};
          _polylines = {};
        });
        return;
      }

      loadDevice(showLoading: true, fitMap: true);
      _startAutoRefresh();
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _mapController?.dispose();
    _mapController = null;
    super.dispose();
  }

  void _startAutoRefresh() {
    _refreshTimer?.cancel();

    if (widget.deviceId == null) return;

    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      loadDevice(showLoading: false, fitMap: false);
    });
  }

  LatLng? _latestKnownPoint() {
    if (_historyPoints.isNotEmpty) return _historyPoints.last;

    final lastLat = device?['last_latitude'];
    final lastLng = device?['last_longitude'];

    final lat = double.tryParse(lastLat?.toString() ?? '');
    final lng = double.tryParse(lastLng?.toString() ?? '');

    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  Future<void> _centerOnLatestPosition() async {
    if (_mapController == null) return;

    final latest = _latestKnownPoint();
    if (latest == null) return;

    await _mapController!.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: latest, zoom: 16),
      ),
    );
  }

  Future<void> loadDevice({
    bool showLoading = true,
    bool fitMap = false,
  }) async {
    if (_requestInFlight || !mounted) return;

    final id = widget.deviceId;
    if (id == null) return;

    _requestInFlight = true;

    if (showLoading) {
      setState(() => loading = true);
    }

    try {
      final storage = const FlutterSecureStorage();
      final api = ApiClient(AppConfig.baseUrl, storage);

      final oldLatest = _historyPoints.isNotEmpty
          ? _historyPoints.last
          : _deviceFallbackPoint(device);

      final responses = await Future.wait([
        api.dio.get('/devices/$id'),
        api.dio.get(
          '/devices/$id/locations',
          queryParameters: {'limit': 100},
        ),
      ]);

      final deviceRes = responses[0].data as Map<String, dynamic>;
      final locationsRes = responses[1].data as Map<String, dynamic>;

      final loadedDevice = deviceRes['device'] as Map<String, dynamic>;
      final rawLocations =
          (locationsRes['locations'] as List?) ?? const <dynamic>[];

      final historyPoints = <LatLng>[];

      for (final item in rawLocations) {
        final map = item as Map<String, dynamic>;
        final lat = double.tryParse(map['latitude'].toString());
        final lng = double.tryParse(map['longitude'].toString());

        if (lat != null && lng != null) {
          historyPoints.add(LatLng(lat, lng));
        }
      }

      final markers = <Marker>{};
      final polylines = <Polyline>{};

      LatLng? latestPoint;

      if (historyPoints.isNotEmpty) {
        latestPoint = historyPoints.last;

        markers.add(
          Marker(
            markerId: const MarkerId('latest'),
            position: latestPoint,
            infoWindow: const InfoWindow(title: 'Aktuálna poloha zariadenia'),
          ),
        );

        if (historyPoints.length >= 2) {
          polylines.add(
            Polyline(
              polylineId: const PolylineId('history'),
              points: historyPoints,
              width: 4,
            ),
          );
        }
      } else {
        latestPoint = _deviceFallbackPoint(loadedDevice);

        if (latestPoint != null) {
          markers.add(
            Marker(
              markerId: const MarkerId('latest'),
              position: latestPoint,
              infoWindow: const InfoWindow(title: 'Aktuálna poloha zariadenia'),
            ),
          );
        }
      }

      if (!mounted) return;

      final hasNewPoint = _pointsDiffer(oldLatest, latestPoint);

      setState(() {
        device = loadedDevice;
        _historyPoints = historyPoints;
        _markers = markers;
        _polylines = polylines;
      });

      if (fitMap && !_hasInitialCameraFit) {
        _hasInitialCameraFit = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _tryFitMap();
        });
      } else if (_followDevice &&
          hasNewPoint &&
          latestPoint != null &&
          _mapController != null) {
        _mapController!.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: latestPoint, zoom: 16),
          ),
        );
      }
    } catch (e, st) {
      debugPrint('MapScreen loadDevice ERROR: $e');
      debugPrint('$st');

      if (!mounted) return;

      if (showLoading && device == null) {
        setState(() {
          _historyPoints = [];
          _markers = {};
          _polylines = {};
        });
      }
    } finally {
      _requestInFlight = false;

      if (showLoading && mounted) {
        setState(() => loading = false);
      }
    }
  }

  LatLng? _deviceFallbackPoint(Map<String, dynamic>? sourceDevice) {
    final lastLat = sourceDevice?['last_latitude'];
    final lastLng = sourceDevice?['last_longitude'];

    final lat = double.tryParse(lastLat?.toString() ?? '');
    final lng = double.tryParse(lastLng?.toString() ?? '');

    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  bool _pointsDiffer(LatLng? a, LatLng? b) {
    if (a == null && b == null) return false;
    if (a == null || b == null) return true;
    return a.latitude != b.latitude || a.longitude != b.longitude;
  }

  void _tryFitMap() {
    if (!mounted || _mapController == null) return;

    try {
      final allPoints = <LatLng>[..._historyPoints];

      if (allPoints.isEmpty) {
        final fallback = _deviceFallbackPoint(device);

        if (fallback != null) {
          _mapController!.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(target: fallback, zoom: 16),
            ),
          );
        }
        return;
      }

      if (allPoints.length == 1) {
        _mapController!.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: allPoints.first, zoom: 16),
          ),
        );
        return;
      }

      final bounds = _boundsFromLatLngList(allPoints);

      final sameLat =
          (bounds.northeast.latitude - bounds.southwest.latitude).abs() <
              0.00001;
      final sameLng =
          (bounds.northeast.longitude - bounds.southwest.longitude).abs() <
              0.00001;

      if (sameLat && sameLng) {
        _mapController!.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: allPoints.last, zoom: 17),
          ),
        );
        return;
      }

      _mapController!.animateCamera(
        CameraUpdate.newLatLngBounds(bounds, 60),
      );
    } catch (e, st) {
      debugPrint('tryFitMap ERROR: $e');
      debugPrint('$st');
    }
  }

  LatLngBounds _boundsFromLatLngList(List<LatLng> points) {
    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLng = points.first.longitude;
    double maxLng = points.first.longitude;

    for (final p in points) {
      minLat = min(minLat, p.latitude);
      maxLat = max(maxLat, p.latitude);
      minLng = min(minLng, p.longitude);
      maxLng = max(maxLng, p.longitude);
    }

    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  bool _isOnline(String? lastSeenIso, bool hasPos) {
    if (!hasPos) return false;
    if (lastSeenIso == null) return false;

    final dt = DateTime.tryParse(lastSeenIso);
    if (dt == null) return false;

    var diff = DateTime.now().toUtc().difference(dt.toUtc());
    if (diff.isNegative) diff = Duration.zero;

    return diff.inMinutes < 3;
  }

  Widget _statusChip(String? lastSeenIso, bool hasPos) {
    final online = _isOnline(lastSeenIso, hasPos);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: online ? const Color(0xFFE7F7EE) : const Color(0xFFF1F1F1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        online ? 'Online' : 'Offline',
        style: TextStyle(
          color: online ? const Color(0xFF15803D) : Colors.grey[700],
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _batteryChip(int? percentage) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: percentage == null
            ? const Color(0xFFF1F1F1)
            : percentage < 0
                ? const Color(0xFFE8F0FE)
                : percentage <= 20
                    ? const Color(0xFFFDECEC)
                    : percentage <= 50
                        ? const Color(0xFFFFF4E5)
                        : const Color(0xFFF1F1F1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        _batteryStatusText(percentage),
        style: TextStyle(
          color: _batteryTextColor(percentage),
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  String _lastSeenText(String? lastSeenIso, bool hasPos) {
    if (!hasPos) return 'Offline (bez polohy)';
    if (lastSeenIso == null) return 'Offline';

    final dt = DateTime.tryParse(lastSeenIso);
    if (dt == null) return 'Offline';

    var diff = DateTime.now().toUtc().difference(dt.toUtc());
    if (diff.isNegative) diff = Duration.zero;

    if (diff.inMinutes < 3) return 'Online • poloha pred ${diff.inMinutes} min';
    if (diff.inHours < 1) return 'Offline • pred ${diff.inMinutes} min';
    return 'Offline • pred ${diff.inHours} hod';
  }

  int? _parseBatteryPercentage(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.round();

    final parsed = double.tryParse(value.toString().trim());
    return parsed?.round();
  }

  String _batteryStatusText(int? percentage) {
    if (percentage == null) return 'Batéria: ?';
    if (percentage < 0) return 'Batéria: Nabíja sa';
    return 'Batéria: $percentage %';
  }

  Color _batteryTextColor(int? percentage) {
    if (percentage == null) return Colors.grey;
    if (percentage < 0) return Colors.blue;
    if (percentage <= 20) return Colors.red;
    if (percentage <= 50) return Colors.orange;
    return Colors.black87;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.deviceId == null) {
      return const Center(child: Text('Vyber obojok v "Moje zvieratá".'));
    }

    final name = (device?['name'] ?? 'Zariadenie').toString();
    final lastSeen = device?['last_seen_at'] as String?;
    final batteryPercentage = _parseBatteryPercentage(
      device?['battery_percentage'],
    );

    final fallback = _deviceFallbackPoint(device);
    final hasPos = fallback != null;

    final pos = fallback ?? const LatLng(48.1486, 17.1077);
    final latestPos = _historyPoints.isNotEmpty ? _historyPoints.last : pos;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          _statusChip(lastSeen, hasPos),
          if (batteryPercentage != null) ...[
            const SizedBox(width: 8),
            _batteryChip(batteryPercentage),
          ],
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => loadDevice(showLoading: true, fitMap: false),
          ),
        ],
      ),
      body: Stack(
        children: [
          GoogleMap(
            key: ValueKey(widget.deviceId),
            initialCameraPosition: CameraPosition(target: pos, zoom: 16),
            onMapCreated: (controller) {
              _mapController = controller;
              if (!_hasInitialCameraFit) {
                _tryFitMap();
              }
            },
            markers: _markers,
            polylines: _polylines,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: true,
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: _floatingPanel(lastSeen, latestPos, hasPos),
          ),
          Positioned(
            right: 12,
            bottom: 92,
            child: FloatingActionButton(
              heroTag: 'center_latest_position',
              mini: true,
              onPressed: hasPos ? _centerOnLatestPosition : null,
              child: const Icon(Icons.my_location),
            ),
          ),
          if (loading)
            const Positioned.fill(
              child: IgnorePointer(
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }

  Widget _floatingPanel(String? lastSeenIso, LatLng pos, bool hasPos) {
    final info = _lastSeenText(lastSeenIso, hasPos);

    return Material(
      elevation: 8,
      shadowColor: Colors.black45,
      borderRadius: BorderRadius.circular(18),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Text(
                info,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: hasPos ? () => _openGoogleNavigation(pos) : null,
              icon: const Icon(Icons.navigation, size: 18),
              label: const Text('Navigovať'),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGoogleNavigation(LatLng pos) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${pos.latitude},${pos.longitude}&travelmode=walking',
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}