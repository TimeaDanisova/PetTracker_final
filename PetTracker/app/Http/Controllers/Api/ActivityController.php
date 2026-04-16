<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Device;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class ActivityController extends Controller
{
    public function day(Request $request, Device $device)
    {
        abort_unless($device->canBeViewedBy($request->user()), 403, 'Nemáš prístup k tomuto obojku.');

        $data = $request->validate([
            'date' => ['nullable', 'date_format:Y-m-d'],
        ]);

        $tz = 'Europe/Bratislava';

        $day = isset($data['date'])
            ? CarbonImmutable::createFromFormat('Y-m-d', $data['date'], $tz)
            : CarbonImmutable::now($tz);

        $startLocal = $day->startOfDay();
        $endLocal   = $day->addDay()->startOfDay(); // exclusive

        $startUtc = $startLocal->setTimezone('UTC');
        $endUtc   = $endLocal->setTimezone('UTC');

        // Filtre proti šumu / teleportom
        $maxGapSeconds = 300; // 5 min
        $maxSpeedMps = 20;    // 20 m/s = 72 km/h

        $rows = DB::select(
            "
            WITH pts AS (
                SELECT
                    device_id,
                    latitude,
                    longitude,
                    created_at,
                    LAG(latitude)  OVER (PARTITION BY device_id ORDER BY created_at) AS prev_lat,
                    LAG(longitude) OVER (PARTITION BY device_id ORDER BY created_at) AS prev_lng,
                    LAG(created_at) OVER (PARTITION BY device_id ORDER BY created_at) AS prev_at
                FROM locations
                WHERE device_id = ?
                  AND created_at >= ?
                  AND created_at <  ?
            ),
            seg AS (
                SELECT
                    created_at,
                    EXTRACT(EPOCH FROM (created_at - prev_at))::int AS dt_sec,
                    ST_DistanceSphere(
                        ST_MakePoint(prev_lng, prev_lat),
                        ST_MakePoint(longitude, latitude)
                    ) AS dist_m
                FROM pts
                WHERE prev_at IS NOT NULL
            ),
            seg2 AS (
                SELECT
                    created_at,
                    dt_sec,
                    dist_m,
                    (dist_m / dt_sec) AS speed_mps
                FROM seg
                WHERE dt_sec BETWEEN 1 AND ?
                  AND (dist_m / dt_sec) <= ?
            )
            SELECT
                EXTRACT(HOUR FROM (created_at AT TIME ZONE 'UTC' AT TIME ZONE ?))::int AS hour_local,
                COALESCE(SUM(dist_m), 0) AS distance_m,
                COALESCE(SUM(dt_sec), 0) AS total_time_s,
                COUNT(*) AS segments_used
            FROM seg2
            GROUP BY hour_local
            ORDER BY hour_local ASC
            ",
            [
                $device->id,
                $startUtc->toDateTimeString(),
                $endUtc->toDateTimeString(),
                $maxGapSeconds,
                $maxSpeedMps,
                $tz,
            ]
        );

        $byHour = array_fill(0, 24, 0.0);
        $totalDist = 0.0;
        $totalTime = 0;
        $segmentsUsed = 0;

        foreach ($rows as $r) {
            $h = (int) $r->hour_local;
            $d = (float) $r->distance_m;

            if ($h >= 0 && $h <= 23) {
                $byHour[$h] = round($d, 2);
            }

            $totalDist += $d;
            $totalTime += (int) $r->total_time_s;
            $segmentsUsed += (int) $r->segments_used;
        }

        $avgDistancePerHour = $totalDist / 24.0;
        $avgSpeedKmh = $totalTime > 0 ? (($totalDist / $totalTime) * 3.6) : 0.0;
        $maxHour = max($byHour);

        $counts = DB::selectOne(
            "
            WITH pts AS (
                SELECT
                    device_id,
                    latitude,
                    longitude,
                    created_at,
                    LAG(latitude)  OVER (PARTITION BY device_id ORDER BY created_at) AS prev_lat,
                    LAG(longitude) OVER (PARTITION BY device_id ORDER BY created_at) AS prev_lng,
                    LAG(created_at) OVER (PARTITION BY device_id ORDER BY created_at) AS prev_at
                FROM locations
                WHERE device_id = ?
                  AND created_at >= ?
                  AND created_at <  ?
            ),
            seg AS (
                SELECT
                    EXTRACT(EPOCH FROM (created_at - prev_at))::int AS dt_sec,
                    ST_DistanceSphere(
                        ST_MakePoint(prev_lng, prev_lat),
                        ST_MakePoint(longitude, latitude)
                    ) AS dist_m
                FROM pts
                WHERE prev_at IS NOT NULL
            )
            SELECT
                COUNT(*) AS seg_total,
                SUM(CASE
                    WHEN dt_sec BETWEEN 1 AND ?
                     AND (dist_m / dt_sec) <= ?
                    THEN 1 ELSE 0 END) AS seg_used
            FROM seg
            ",
            [
                $device->id,
                $startUtc->toDateTimeString(),
                $endUtc->toDateTimeString(),
                $maxGapSeconds,
                $maxSpeedMps,
            ]
        );

        $segTotal = (int) ($counts->seg_total ?? 0);
        $segUsed  = (int) ($counts->seg_used ?? 0);
        $segSkipped = max(0, $segTotal - $segUsed);

        return response()->json([
            'device_id' => $device->id,
            'date' => $startLocal->format('Y-m-d'),
            'timezone' => $tz,
            'unit' => 'm',

            'total_distance_m' => round($totalDist, 2),
            'total_distance_km' => round($totalDist / 1000.0, 3),

            'avg_distance_per_hour_m' => round($avgDistancePerHour, 2),
            'avg_speed_kmh' => round($avgSpeedKmh, 2),

            'by_hour_m' => $byHour,
            'max_hour_m' => round($maxHour, 2),

            'segments_used' => $segUsed,
            'segments_skipped' => $segSkipped,

            'filters' => [
                'max_gap_seconds' => $maxGapSeconds,
                'max_speed_mps' => $maxSpeedMps,
            ],
        ]);
    }

    public function week(Request $request, Device $device)
    {
        abort_unless($device->canBeViewedBy($request->user()), 403, 'Nemáš prístup k tomuto obojku.');

        $data = $request->validate([
            'date' => ['nullable', 'date_format:Y-m-d'],
        ]);

        $tz = 'Europe/Bratislava';

        $ref = isset($data['date'])
            ? CarbonImmutable::createFromFormat('Y-m-d', $data['date'], $tz)
            : CarbonImmutable::now($tz);

        $startLocal = $ref->startOfWeek();     // Po 00:00
        $endLocal   = $startLocal->addDays(7); // exclusive

        return $this->dailyRangeSummary($device, $startLocal, $endLocal, $tz, 'week');
    }

    public function month(Request $request, Device $device)
    {
        abort_unless($device->canBeViewedBy($request->user()), 403, 'Nemáš prístup k tomuto obojku.');

        $data = $request->validate([
            'date' => ['nullable', 'date_format:Y-m-d'],
        ]);

        $tz = 'Europe/Bratislava';

        $ref = isset($data['date'])
            ? CarbonImmutable::createFromFormat('Y-m-d', $data['date'], $tz)
            : CarbonImmutable::now($tz);

        $startLocal = $ref->startOfMonth();
        $endLocal   = $startLocal->addMonth(); // exclusive

        return $this->dailyRangeSummary($device, $startLocal, $endLocal, $tz, 'month');
    }

    /**
     * Spoločná logika: vzdialenosť po dňoch v lokálnej TZ (week/month)
     */
    private function dailyRangeSummary(Device $device, CarbonImmutable $startLocal, CarbonImmutable $endLocal, string $tz, string $period)
    {
        $maxGapSeconds = 300;
        $maxSpeedMps = 20;

        $startUtc = $startLocal->setTimezone('UTC');
        $endUtc   = $endLocal->setTimezone('UTC');

        $rows = DB::select(
            "
            WITH pts AS (
                SELECT
                    device_id,
                    latitude,
                    longitude,
                    created_at,
                    LAG(latitude)  OVER (PARTITION BY device_id ORDER BY created_at) AS prev_lat,
                    LAG(longitude) OVER (PARTITION BY device_id ORDER BY created_at) AS prev_lng,
                    LAG(created_at) OVER (PARTITION BY device_id ORDER BY created_at) AS prev_at
                FROM locations
                WHERE device_id = ?
                  AND created_at >= ?
                  AND created_at <  ?
            ),
            seg AS (
                SELECT
                    created_at,
                    EXTRACT(EPOCH FROM (created_at - prev_at))::int AS dt_sec,
                    ST_DistanceSphere(
                        ST_MakePoint(prev_lng, prev_lat),
                        ST_MakePoint(longitude, latitude)
                    ) AS dist_m
                FROM pts
                WHERE prev_at IS NOT NULL
            ),
            seg2 AS (
                SELECT
                    created_at,
                    dt_sec,
                    dist_m,
                    (dist_m / dt_sec) AS speed_mps,
                    ((created_at AT TIME ZONE 'UTC' AT TIME ZONE ?)::date) AS day_local
                FROM seg
                WHERE dt_sec BETWEEN 1 AND ?
                  AND (dist_m / dt_sec) <= ?
            )
            SELECT
                day_local,
                SUM(dist_m) AS distance_m,
                SUM(dt_sec) AS time_s,
                COUNT(*) AS segments_used
            FROM seg2
            GROUP BY day_local
            ORDER BY day_local ASC
            ",
            [
                $device->id,
                $startUtc->toDateTimeString(),
                $endUtc->toDateTimeString(),
                $tz,
                $maxGapSeconds,
                $maxSpeedMps,
            ]
        );

        $map = [];
        $totalDist = 0.0;
        $totalTime = 0;
        $segmentsUsed = 0;

        foreach ($rows as $r) {
            $day = (string) $r->day_local;
            $dist = (float) $r->distance_m;
            $time = (int) $r->time_s;
            $seg  = (int) $r->segments_used;

            $map[$day] = [
                'distance_m' => round($dist, 2),
                'time_s' => $time,
                'segments_used' => $seg,
            ];

            $totalDist += $dist;
            $totalTime += $time;
            $segmentsUsed += $seg;
        }

        $weekdayMap = [
            1 => 'Po',
            2 => 'Ut',
            3 => 'St',
            4 => 'Št',
            5 => 'Pi',
            6 => 'So',
            7 => 'Ne',
        ];

        $days = [];
        $cursor = $startLocal;

        while ($cursor < $endLocal) {
            $d = $cursor->format('Y-m-d');

            if ($period === 'week') {
                $iso = (int) $cursor->isoWeekday();
                $days[] = [
                    'date' => $d,
                    'label' => $weekdayMap[$iso] ?? (string)$iso,
                    'weekday' => $iso,
                    'distance_m' => $map[$d]['distance_m'] ?? 0.0,
                ];
            } else {
                $dayNum = (int) $cursor->format('j');
                $days[] = [
                    'date' => $d,
                    'label' => (string) $dayNum,
                    'day' => $dayNum,
                    'distance_m' => $map[$d]['distance_m'] ?? 0.0,
                ];
            }

            $cursor = $cursor->addDay();
        }

        $avgSpeedKmh = $totalTime > 0 ? (($totalDist / $totalTime) * 3.6) : 0.0;

        $maxDay = 0.0;
        foreach ($days as $it) {
            $maxDay = max($maxDay, (float) $it['distance_m']);
        }

        return response()->json([
            'device_id' => $device->id,
            'period' => $period,
            'timezone' => $tz,
            'unit' => 'm',

            'from' => $startLocal->format('Y-m-d'),
            'to' => $endLocal->subDay()->format('Y-m-d'),

            'total_distance_m' => round($totalDist, 2),
            'total_distance_km' => round($totalDist / 1000.0, 3),
            'avg_speed_kmh' => round($avgSpeedKmh, 2),

            'days' => $days,
            'max_day_m' => round($maxDay, 2),

            'segments_used' => $segmentsUsed,
            'filters' => [
                'max_gap_seconds' => $maxGapSeconds,
                'max_speed_mps' => $maxSpeedMps,
            ],
        ]);
    }
}
