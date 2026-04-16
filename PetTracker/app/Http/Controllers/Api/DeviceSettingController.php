<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Device;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use App\Jobs\SendDeviceCommand;
use App\Models\DeviceCommand;
use Illuminate\Support\Str;

class DeviceSettingController extends Controller
{
    public function show(Request $request, Device $device)
    {
        $user = $request->user();

        // Ak route nebude za auth middleware, nech to nezablokuje testovanie
        if ($user && !$device->canBeViewedBy($user)) {
            return response()->json([
                'success' => false,
                'message' => 'Nemáš prístup k tomuto zariadeniu.',
            ], 403);
        }

        $settings = DB::table('device_settings')
            ->where('device_id', $device->id)
            ->first();

        // Ak settings ešte neexistujú, vytvor default
        if (!$settings) {
            DB::table('device_settings')->insert([
                'device_id' => $device->id,
                'telemetry_interval_seconds' => 60,
                'gps_poll_interval_seconds' => 20,
                'alerts_enabled' => true,
                'geofence_enabled' => true,
                'created_at' => now(),
                'updated_at' => now(),
            ]);

            $settings = DB::table('device_settings')
                ->where('device_id', $device->id)
                ->first();
        }

        return response()->json([
            'success' => true,
            'device' => [
                'id' => $device->id,
                'name' => $device->name,
                'is_active' => $device->is_active,
            ],
            'settings' => $settings,
        ]);
    }

    public function update(Request $request, Device $device)
    {
        $user = $request->user();

        if ($user && !$device->canBeEditedBy($user)) {
            return response()->json([
                'success' => false,
                'message' => 'Nemáš právo upravovať nastavenia tohto zariadenia.',
            ], 403);
        }

        $validated = $request->validate([
            'telemetry_interval_seconds' => ['sometimes', 'integer', 'min:5', 'max:86400'],
            'gps_poll_interval_seconds' => ['sometimes', 'integer', 'min:5', 'max:86400'],
            'alerts_enabled' => ['sometimes', 'boolean'],
            'geofence_enabled' => ['sometimes', 'boolean'],
        ]);

        $existing = DB::table('device_settings')
            ->where('device_id', $device->id)
            ->first();

        $oldGpsInterval = $existing?->gps_poll_interval_seconds;

        if (!$existing) {
            DB::table('device_settings')->insert([
                'device_id' => $device->id,
                'telemetry_interval_seconds' => $validated['telemetry_interval_seconds'] ?? 60,
                'gps_poll_interval_seconds' => $validated['gps_poll_interval_seconds'] ?? 20,
                'alerts_enabled' => $validated['alerts_enabled'] ?? true,
                'geofence_enabled' => $validated['geofence_enabled'] ?? true,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        } elseif (!empty($validated)) {
            DB::table('device_settings')
                ->where('device_id', $device->id)
                ->update([
                    ...$validated,
                    'updated_at' => now(),
                ]);
        }

        $settings = DB::table('device_settings')
            ->where('device_id', $device->id)
            ->first();

        $newGpsInterval = $settings?->gps_poll_interval_seconds;

        // MQTT príkaz odošli len vtedy, ak bol v požiadavke zadaný GPS interval a jeho hodnota sa naozaj zmenila
        if (
            array_key_exists('gps_poll_interval_seconds', $validated) &&
            (int) $oldGpsInterval !== (int) $newGpsInterval
        ) {
            $command = DeviceCommand::create([
                'request_id' => (string) Str::uuid(),
                'device_id' => $device->id,
                'command' => 'set_interval',
                'data' => [
                    'target' => 'gps',
                    'seconds' => (int) $newGpsInterval,
                    'persist' => true,
                ],
                'status' => 'queued',
                'issued_at' => now(),
                'requested_by_user_id' => $user?->id,
            ]);

            SendDeviceCommand::dispatch($command->id);
        }

        return response()->json([
            'success' => true,
            'message' => 'Nastavenia boli uložené.',
            'settings' => $settings,
        ]);
    }

}
