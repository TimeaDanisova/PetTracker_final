import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';

enum ActivityPeriod { day, week }

// --- POMOCNÁ FUNKCIA (Globálna, aby ju videli všetky triedy) ---
double niceMax(double max) {
  if (max <= 0) return 250;
  if (max <= 250) return 250;
  if (max <= 500) return 500;
  if (max <= 1000) return 1000;
  if (max <= 1500) return 1500;
  if (max <= 2000) return 2000;
  return (max / 500).ceil() * 500.0;
}

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key, required this.deviceId});

  final int? deviceId;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  ActivityPeriod _period = ActivityPeriod.day;
  DateTime _selectedDate = DateTime.now();

  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _data;

  String _fmtYmd(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  DateTime _startOfWeek(DateTime d) {
    final weekday = d.weekday;
    return DateTime(d.year, d.month, d.day).subtract(Duration(days: weekday - 1));
  }

  DateTime _endOfWeek(DateTime d) => _startOfWeek(d).add(const Duration(days: 6));

  String _weekTitle(DateTime d) {
    final s = _startOfWeek(d);
    final e = _endOfWeek(d);
    String ddMm(DateTime x) => '${x.day.toString().padLeft(2, '0')}.${x.month.toString().padLeft(2, '0')}.';
    return '${ddMm(s)}–${ddMm(e)}';
  }

  Future<void> _load() async {
    final id = widget.deviceId;
    if (id == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final storage = const FlutterSecureStorage();
      final api = ApiClient(AppConfig.baseUrl, storage);
      final dateStr = _fmtYmd(_selectedDate);

      final path = switch (_period) {
        ActivityPeriod.day => '/devices/$id/activity/day?date=$dateStr',
        ActivityPeriod.week => '/devices/$id/activity/week?date=$dateStr',
      };

      final res = await api.dio.get(path);
      setState(() => _data = res.data as Map<String, dynamic>);
    } catch (_) {
      setState(() => _error = 'Nepodarilo sa načítať aktivitu.');
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ActivityScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deviceId != widget.deviceId) {
      _load();
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      _load();
    }
  }

  void _shiftWeek(int deltaWeeks) {
    setState(() => _selectedDate = _selectedDate.add(Duration(days: 7 * deltaWeeks)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.deviceId == null) {
      return const Center(child: Text('Vyber obojok v "Moje zvieratá".'));
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Aktivita', style: TextStyle(fontWeight: FontWeight.w700)),
            Text(
              _period == ActivityPeriod.day
                  ? '${_selectedDate.day.toString().padLeft(2, '0')}.${_selectedDate.month.toString().padLeft(2, '0')}.${_selectedDate.year}'
                  : _weekTitle(_selectedDate),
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
          if (_period == ActivityPeriod.day)
            IconButton(
              icon: const Icon(Icons.calendar_today),
              onPressed: _pickDate,
            )
          else ...[
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _shiftWeek(-1),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _shiftWeek(1),
            ),
          ],
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            _periodSelector(),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Text(_error!))
                      : _data == null
                          ? const Center(child: Text('Žiadne dáta.'))
                          : _buildChart(_data!),
            ),
            if (_data != null) _summary(_data!),
          ],
        ),
      ),
    );
  }

  Widget _periodSelector() {
    return Row(
      children: [
        ChoiceChip(
          label: const Text('Deň'),
          selected: _period == ActivityPeriod.day,
          onSelected: (_) {
            setState(() => _period = ActivityPeriod.day);
            _load();
          },
        ),
        const SizedBox(width: 8),
        ChoiceChip(
          label: const Text('Týždeň'),
          selected: _period == ActivityPeriod.week,
          onSelected: (_) {
            setState(() => _period = ActivityPeriod.week);
            _load();
          },
        ),
      ],
    );
  }

  Widget _buildChart(Map<String, dynamic> data) {
    if (_period == ActivityPeriod.day) {
      final byHour = (data['by_hour_m'] as List).map((e) => (e as num).toDouble()).toList();
      final maxM = (data['max_hour_m'] as num?)?.toDouble() ?? 1.0;
      return DayActivityChart(byHourM: byHour, maxM: maxM);
    }

    // --- TÝŽDENNÝ GRAF ---
    final days = (data['days'] as List).cast<Map<String, dynamic>>();
    final maxDayM = (data['max_day_m'] as num?)?.toDouble() ?? 1.0;

    final useKm = maxDayM >= 1000;
    
    // Použitie niceMax pre stabilitu osi
    final double niceMaxVal = niceMax(maxDayM); 
    final double maxY = useKm ? (niceMaxVal / 1000.0) : niceMaxVal;

    // Fix: Definícia pekného intervalu (napr. každých 0.5 km alebo 50 metrov)
    final double yInterval = useKm ? 0.5 : (niceMaxVal / 5);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(useKm ? 'Vzdialenosť (km)' : 'Vzdialenosť (m)',
            style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Expanded(
          child: BarChart(
            BarChartData(
              maxY: maxY,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: yInterval,
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= days.length) return const SizedBox.shrink();
                      return Text(days[i]['label'].toString());
                    },
                  ),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    interval: yInterval,
                    getTitlesWidget: (value, meta) {
                      if (useKm) return Text(value.toStringAsFixed(1));
                      return Text(value.toStringAsFixed(0));
                    },
                  ),
                ),
              ),
              barGroups: List.generate(days.length, (i) {
                final m = (days[i]['distance_m'] as num).toDouble();
                final v = useKm ? (m / 1000.0) : m;
                return BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: v,
                      width: 18,
                      borderRadius: BorderRadius.circular(4),
                      color: const Color(0xFF3B82F6),
                    )
                  ],
                );
              }),
            ),
          ),
        ),
      ],
    );
  }

  Widget _summary(Map<String, dynamic> data) {
    final totalKm = (data['total_distance_km'] as num?)?.toDouble() ?? 0.0;
    final avgSpeed = (data['avg_speed_kmh'] as num?)?.toDouble() ?? 0.0;
    final avgPerHourM = (data['avg_distance_per_hour_m'] as num?)?.toDouble();

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(blurRadius: 10, offset: Offset(0, 4), color: Color(0x14000000)),
        ],
      ),
      child: Column(
        children: [
          _row('Celková vzdialenosť', '${totalKm.toStringAsFixed(2)} km'),
          if (avgPerHourM != null) _row('Priemer za hodinu', '${avgPerHourM.toStringAsFixed(0)} m'),
          _row('Priemerná rýchlosť', '${avgSpeed.toStringAsFixed(1)} km/h'),
        ],
      ),
    );
  }

  Widget _row(String left, String right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(left, style: const TextStyle(color: Colors.black54))),
          Text(right, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// -------- DAY CHART --------

class DayActivityChart extends StatelessWidget {
  const DayActivityChart({super.key, required this.byHourM, required this.maxM});

  final List<double> byHourM;
  final double maxM;

  @override
  Widget build(BuildContext context) {
    final safeMax = niceMax(maxM);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Vzdialenosť (m)', style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        _xAxisLabels(safeMax),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            itemCount: 24,
            itemBuilder: (_, h) {
              final value = byHourM[h];
              final showLabel = h % 4 == 0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 54,
                      child: Text(showLabel ? '$h:00' : '',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Expanded(child: _barRow(value, safeMax)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _barRow(double value, double max) {
    final ratio = (value / max).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final ticks = [0.25, 0.5, 0.75];
        return Stack(
          alignment: Alignment.centerLeft,
          children: [
            Container(
              height: 10,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            ...ticks.map((t) => Positioned(
                  left: w * t,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 1, color: const Color(0x33000000)),
                )),
            Container(
              height: 10,
              width: w * ratio,
              decoration: BoxDecoration(
                color: const Color(0xFF3B82F6),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _xAxisLabels(double max) {
    final ticks = [0.0, 0.25, 0.5, 0.75, 1.0].map((t) => max * t).toList();
    return Row(
      children: [
        const SizedBox(width: 54),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: ticks
                .map((v) => Text('${v.toStringAsFixed(0)} m',
                    style: const TextStyle(fontSize: 12, color: Colors.black54)))
                .toList(),
          ),
        ),
      ],
    );
  }
}