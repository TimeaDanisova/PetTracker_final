<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Device;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Log;
use App\Models\User;
use App\Services\FcmService;

class LocationController extends Controller
{
    public function store(Request $request, Device $device)
    {
        // device autentifikácia
        $deviceKey = $request->header('X-Device-Key');

        if (! $deviceKey) {
            Log::warning('Device auth failed: missing key', [
                'device_id' => $device->id,
                'ip' => $request->ip(),
                'ua' => $request->userAgent(),
            ]);
            return response()->json(['message' => 'Chýba device key.'], 401);
        }

        if (! $device->device_key_hash) {
            return response()->json(['message' => 'Device nie je pripravený na device autentifikáciu.'], 500);
        }

        if (! Hash::check($deviceKey, $device->device_key_hash)) {
            Log::warning('Device auth failed: invalid key', [
                'device_id' => $device->id,
                'ip' => $request->ip(),
                'ua' => $request->userAgent(),
            ]);
            return response()->json(['message' => 'Neplatný device key.'], 401);
        }

        // validácia polohy
        $data = $request->validate([
            'latitude' => ['required', 'numeric', 'between:-90,90'],
            'longitude' => ['required', 'numeric', 'between:-180,180'],
            'speed_kmph' => ['nullable', 'numeric'],
            'altitude_m' => ['nullable', 'numeric'],
            'accuracy_m' => ['nullable', 'numeric'],
            'visible_satellites' => ['nullable', 'integer', 'min:0'],
            'used_satellites' => ['nullable', 'integer', 'min:0'],
            'fix_time' => ['nullable', 'date'],
            'raw_payload' => ['nullable', 'array'],
        ]);

        $now = now();
        $event = null;

        $location = DB::transaction(function () use ($device, $data, $now) {
            $location = $device->locations()->create([
                'latitude' => $data['latitude'],
                'longitude' => $data['longitude'],
                'speed_kmph' => $data['speed_kmph'] ?? null,
                'altitude_m' => $data['altitude_m'] ?? null,
                'accuracy_m' => $data['accuracy_m'] ?? null,
                'visible_satellites' => $data['visible_satellites'] ?? null,
                'used_satellites' => $data['used_satellites'] ?? null,
                'fix_time' => $data['fix_time'] ?? null,
                'raw_payload' => $data['raw_payload'] ?? null,
            ]);

            $candidateTime = $location->fix_time ?? $location->created_at;
            $currentTime = $device->last_location_at;

            $device->last_seen_at = $now;

            if ($currentTime === null || $candidateTime >= $currentTime) {
                $device->last_latitude = $location->latitude;
                $device->last_longitude = $location->longitude;
                $device->last_location_at = $candidateTime;
            }

            $device->save();

            return $location;
        });

        // geofence polygon kontrola + eventy
        $device->loadMissing('settings');
        $settings = $device->settings;

        if ($settings && $settings->geofence_enabled) {
            $row = DB::selectOne(
                "SELECT
                    geofence_polygon IS NOT NULL AS has_poly,
                    ST_Contains(
                        geofence_polygon,
                        ST_SetSRID(ST_MakePoint(?, ?), 4326)
                    ) AS inside
                 FROM device_settings
                 WHERE device_id = ?",
                [
                    (float) $data['longitude'],
                    (float) $data['latitude'],
                    $device->id,
                ]
            );

            if ($row && $row->has_poly) {
                $isInside = (bool) $row->inside;
                $prev = $device->geofence_is_inside;

                $device->forceFill([
                    'geofence_is_inside' => $isInside,
                    'geofence_last_checked_at' => $now,
                ])->save();

                if ($prev !== null && $prev === true && $isInside === false) {
                    $event = $device->events()->create([
                        'type' => 'geofence_exit',
                        'message' => 'Zvieratko opustilo bezpečnú zónu.',
                        'latitude' => $data['latitude'],
                        'longitude' => $data['longitude'],
                        'data' => [
                            'checked_at' => $now->toISOString(),
                        ],
                    ]);

                    try {
                        $recipients = User::query()
                            ->where('id', $device->user_id)
                            ->orWhereHas('sharedDevices', fn($q) => $q->where('devices.id', $device->id))
                            ->with('pushTokens')
                            ->get();

                        $tokens = $recipients
                            ->flatMap(fn($u) => $u->pushTokens->pluck('token'))
                            ->unique()
                            ->values()
                            ->all();

                        app(FcmService::class)->sendToTokens(
                            $tokens,
                            'Geofence výstraha',
                            'Zvieratko opustilo bezpečnú zónu.',
                            [
                                'type' => 'geofence_exit',
                                'device_id' => (string) $device->id,
                                'event_id' => (string) $event->id,
                            ]
                        );
                    } catch (\Throwable $e) {
                        Log::error('FCM send failed', [
                            'device_id' => $device->id,
                            'event_id' => $event->id ?? null,
                            'error' => $e->getMessage(),
                        ]);
                    }
                }

                if ($prev !== null && $prev === false && $isInside === true) {
                    $event = $device->events()->create([
                        'type' => 'geofence_enter',
                        'message' => 'Zvieratko sa vrátilo do bezpečnej zóny.',
                        'latitude' => $data['latitude'],
                        'longitude' => $data['longitude'],
                        'data' => [
                            'checked_at' => $now->toISOString(),
                        ],
                    ]);
                }
            }
        }

        return response()->json([
            'id' => $location->id,
            'device_id' => $device->id,
            'latitude' => $location->latitude,
            'longitude' => $location->longitude,
            'created_at' => $location->created_at,
        ], 201);
    }
}
