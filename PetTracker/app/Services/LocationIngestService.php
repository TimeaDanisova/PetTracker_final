<?php

namespace App\Services;

// TOTO ZMAZAT
use App\Models\Device;
use App\Models\User;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

class LocationIngestService
{
    public function __construct(
        private readonly FcmService $fcm,
    ) {}

    public function ingest(Device $device, float $lat, float $lng, ?Carbon $now = null): array
    {
        $now = $now ?? now();

        return DB::transaction(function () use ($device, $lat, $lng, $now) {
            // história
            $location = $device->locations()->create([
                'latitude' => $lat,
                'longitude' => $lng,
            ]);

            // realtime fields
            $device->forceFill([
                'last_seen_at' => $now,
                'last_lat' => $lat,
                'last_lng' => $lng,
                'last_location_at' => $now,
            ])->save();

            // geofence + event
            $event = null;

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
                    [$lng, $lat, $device->id]
                );

                if ($row && $row->has_poly) {
                    $isInside = (bool) $row->inside;
                    $prev = $device->geofence_is_inside; // null|bool

                    $device->forceFill([
                        'geofence_is_inside' => $isInside,
                        'geofence_last_checked_at' => $now,
                    ])->save();

                    // EXIT
                    if ($prev !== null && $prev === true && $isInside === false) {
                        $event = $device->events()->create([
                            'type' => 'geofence_exit',
                            'message' => 'Zvieratko opustilo bezpečnú zónu.',
                            'latitude' => $lat,
                            'longitude' => $lng,
                            'data' => [
                                'checked_at' => $now->toISOString(),
                            ],
                        ]);

                        $this->notifyGeofence($device, $event->id, 'geofence_exit');
                    }

                    // ENTER (voliteľne aj push)
                    if ($prev !== null && $prev === false && $isInside === true) {
                        $event = $device->events()->create([
                            'type' => 'geofence_enter',
                            'message' => 'Zvieratko sa vrátilo do bezpečnej zóny.',
                            'latitude' => $lat,
                            'longitude' => $lng,
                            'data' => [
                                'checked_at' => $now->toISOString(),
                            ],
                        ]);

                        // ak push aj na enter, odkomentuj:
                        // $this->notifyGeofence($device, $event->id, 'geofence_enter');
                    }
                }
            }

            return [
                'location' => $location,
                'event' => $event,
            ];
        });
    }

    private function notifyGeofence(Device $device, int $eventId, string $type): void
    {
        try {
            $recipients = User::query()
                ->where('id', $device->user_id)
                ->orWhereHas('sharedDevices', fn ($q) => $q->where('devices.id', $device->id))
                ->with('pushTokens')
                ->get();

            $tokens = $recipients
                ->flatMap(fn ($u) => $u->pushTokens->pluck('token'))
                ->unique()
                ->values()
                ->all();

            if (empty($tokens)) return;

            $title = 'Geofence výstraha';
            $body = $type === 'geofence_exit'
                ? 'Zvieratko opustilo bezpečnú zónu.'
                : 'Zvieratko sa vrátilo do bezpečnej zóny.';

            $this->fcm->sendToTokens(
                $tokens,
                $title,
                $body,
                [
                    'type' => $type,
                    'device_id' => (string) $device->id,
                    'event_id' => (string) $eventId,
                ]
            );
        } catch (\Throwable $e) {
            Log::error('FCM send failed', [
                'device_id' => $device->id,
                'event_id' => $eventId,
                'type' => $type,
                'error' => $e->getMessage(),
            ]);
        }
    }
}