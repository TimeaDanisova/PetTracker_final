<?php

namespace App\Console\Commands;

use App\Models\Device;
use App\Models\DeviceCommand;
use App\Models\Location;
use Carbon\Carbon;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use PhpMqtt\Client\Facades\MQTT;
use Throwable;

class ConsumeDeviceMqtt extends Command
{
    protected $signature = 'mqtt:consume-devices';
    protected $description = 'Consume PetTracker MQTT messages continuously';

    public function handle(): int
    {
        $mqtt = MQTT::connection('subscriber');

        $handler = function (string $topic, string $message, bool $retained) {
            $this->line(sprintf('[%s] %s', $topic, $message));

            try {
                $data = json_decode($message, true);

                if (!is_array($data)) {
                    Log::warning('Invalid MQTT JSON payload', [
                        'topic' => $topic,
                        'message' => $message,
                        'retained' => $retained,
                    ]);
                    return;
                }

                $parts = explode('/', $topic);

                // expected:
                // pettracker/devices/{deviceId}/{type}
                // pettracker/devices/{deviceId}/cmd/ack
                if (count($parts) < 4) {
                    Log::warning('Unexpected MQTT topic shape', [
                        'topic' => $topic,
                        'payload' => $data,
                    ]);
                    return;
                }

                $deviceId = $parts[2];
                $type = $parts[3];
                $subType = $parts[4] ?? null;

                match (true) {
                    $type === 'telemetry' => $this->handleTelemetry($deviceId, $data),
                    $type === 'location' => $this->handleLocation($deviceId, $data),
                    $type === 'status' => $this->handleStatus($deviceId, $data),
                    $type === 'cmd' && $subType === 'ack' => $this->handleCommandAck($deviceId, $data),
                    default => $this->handleOther($deviceId, $topic, $data),
                };
            } catch (Throwable $e) {
                Log::error('MQTT message handling failed', [
                    'topic' => $topic,
                    'message' => $message,
                    'error' => $e->getMessage(),
                ]);
            }
        };

        $mqtt->subscribe('pettracker/devices/+/telemetry', $handler, 0);
        $mqtt->subscribe('pettracker/devices/+/location', $handler, 0);
        $mqtt->subscribe('pettracker/devices/+/status', $handler, 0);
        $mqtt->subscribe('pettracker/devices/+/cmd/ack', $handler, 0);

        $this->info('MQTT consumer connected and listening...');

        $mqtt->loop(true);

        return self::SUCCESS;
    }

    protected function handleTelemetry(string $deviceId, array $data): void
    {
        $device = Device::find((int) $deviceId);

        if (!$device) {
            Log::warning('Telemetry received for unknown device', [
                'device_id' => $deviceId,
                'payload' => $data,
            ]);
            return;
        }

        $now = now();
        $batteryPercentage = $this->extractBatteryPercentage($data);

        $device->update([
            'last_seen_at' => $now,
            'last_telemetry_at' => $now,
            'firmware_version' => $data['fw'] ?? $device->firmware_version,
            'is_online' => true,
            'last_telemetry_payload' => $data,
            'battery_percentage' => $batteryPercentage ?? $device->battery_percentage,
        ]);

        Log::info('Telemetry processed', [
            'device_id' => $deviceId,
            'battery_percentage' => $batteryPercentage,
        ]);
    }

    protected function handleLocation(string $deviceId, array $data): void
    {
        $device = Device::find((int) $deviceId);

        if (!$device) {
            Log::warning('Location received for unknown device', [
                'device_id' => $deviceId,
                'payload' => $data,
            ]);
            return;
        }

        $hasFix = (bool) ($data['gps_fix'] ?? false);
        $latitude = $data['latitude'] ?? null;
        $longitude = $data['longitude'] ?? null;

        if (!$hasFix) {
            Log::info('Location message without GPS fix ignored', [
                'device_id' => $deviceId,
                'payload' => $data,
            ]);
            return;
        }

        if (!$this->isValidCoordinatePair($latitude, $longitude)) {
            Log::warning('Location payload invalid or incomplete', [
                'device_id' => $deviceId,
                'payload' => $data,
            ]);
            return;
        }

        $fixTime = $this->parseFixTime($data['fix_time_utc'] ?? null);

        DB::transaction(function () use ($device, $deviceId, $data, $latitude, $longitude, $fixTime) {
            $existingLocation = null;

            if ($fixTime !== null) {
                $existingLocation = Location::query()
                    ->where('device_id', $device->id)
                    ->where('fix_time', $fixTime)
                    ->where('latitude', (float) $latitude)
                    ->where('longitude', (float) $longitude)
                    ->first();
            }

            if ($existingLocation) {
                $location = $existingLocation;

                Log::info('Duplicate location skipped', [
                    'device_id' => $deviceId,
                    'latitude' => $latitude,
                    'longitude' => $longitude,
                    'fix_time' => $fixTime?->toISOString(),
                ]);
            } else {
                $location = $device->locations()->create([
                    'device_id' => $device->id,
                    'latitude' => (float) $latitude,
                    'longitude' => (float) $longitude,
                    'speed_kmph' => $this->nullableFloat($data['speed_kmph'] ?? null),
                    'altitude_m' => $this->nullableFloat($data['altitude_m'] ?? null),
                    'accuracy_m' => $this->nullableFloat($data['accuracy_m'] ?? null),
                    'visible_satellites' => $this->nullableInt($data['visible_satellites'] ?? null),
                    'used_satellites' => $this->nullableInt($data['used_satellites'] ?? null),
                    'fix_time' => $fixTime,
                    'raw_payload' => $data,
                ]);

                Log::info('Location stored from location topic', [
                    'device_id' => $deviceId,
                    'latitude' => $latitude,
                    'longitude' => $longitude,
                    'fix_time' => $fixTime?->toISOString(),
                ]);
            }

            $candidateTime = $location->fix_time ?? $location->created_at;
            $currentTime = $device->last_location_at;

            $update = [
                'last_seen_at' => now(),
                'is_online' => true,
            ];

            if ($currentTime === null || $candidateTime >= $currentTime) {
                $update['last_latitude'] = $location->latitude;
                $update['last_longitude'] = $location->longitude;
                $update['last_location_at'] = $candidateTime;
            }

            $device->update($update);
        });
    }

    protected function handleStatus(string $deviceId, array $data): void
    {
        $device = Device::find((int) $deviceId);

        if (!$device) {
            Log::warning('Status received for unknown device', [
                'device_id' => $deviceId,
                'payload' => $data,
            ]);
            return;
        }

        $status = $data['status'] ?? null;

        $device->update([
            'last_seen_at' => now(),
            'is_online' => $status === 'online',
            'last_status_payload' => $data,
        ]);
    }

    protected function handleCommandAck(string $deviceId, array $data): void
    {
        $requestId = $data['request_id'] ?? null;

        if (!$requestId) {
            Log::warning('ACK missing request_id', [
                'device_id' => $deviceId,
                'payload' => $data,
            ]);
            return;
        }

        $deviceCommand = DeviceCommand::where('request_id', $requestId)->first();

        if (!$deviceCommand) {
            Log::warning('ACK received for unknown request_id', [
                'device_id' => $deviceId,
                'request_id' => $requestId,
                'payload' => $data,
            ]);
            return;
        }

        if ((string) $deviceCommand->device_id !== (string) $deviceId) {
            Log::warning('ACK device_id does not match stored command device_id', [
                'topic_device_id' => $deviceId,
                'command_device_id' => $deviceCommand->device_id,
                'request_id' => $requestId,
                'payload' => $data,
            ]);
        }

        $deviceCommand->update([
            'status' => 'acknowledged',
            'result' => $data['result'] ?? null,
            'ack_payload' => $data,
            'acknowledged_at' => now(),
            'error_message' => null,
        ]);

        Log::info('Device command acknowledged', [
            'device_id' => $deviceId,
            'request_id' => $requestId,
            'result' => $data['result'] ?? null,
        ]);
    }

    protected function handleOther(string $deviceId, string $topic, array $data): void
    {
        Log::info('Unhandled device MQTT message', [
            'device_id' => $deviceId,
            'topic' => $topic,
            'payload' => $data,
        ]);
    }

    protected function isValidCoordinatePair(mixed $latitude, mixed $longitude): bool
    {
        if (!is_numeric($latitude) || !is_numeric($longitude)) {
            return false;
        }

        $latitude = (float) $latitude;
        $longitude = (float) $longitude;

        if ($latitude < -90 || $latitude > 90) {
            return false;
        }

        if ($longitude < -180 || $longitude > 180) {
            return false;
        }

        if ($latitude === 0.0 && $longitude === 0.0) {
            return false;
        }

        return true;
    }

    protected function parseFixTime(?string $value): ?Carbon
    {
        if (!$value) {
            return null;
        }

        try {
            return Carbon::parse($value)->utc();
        } catch (Throwable) {
            return null;
        }
    }

    protected function nullableFloat(mixed $value): ?float
    {
        return is_numeric($value) ? (float) $value : null;
    }

    protected function nullableInt(mixed $value): ?int
    {
        return is_numeric($value) ? (int) $value : null;
    }

    protected function extractBatteryPercentage(array $data): ?int
    {
        $value = $data['battery_percentage'] ?? null;

        if (!is_numeric($value)) {
            return null;
        }

        $value = (int) $value;

        // Firmware uses -1 for invalid / USB-powered / unknown.
        if ($value < 0) {
            return null;
        }

        if ($value > 100) {
            $value = 100;
        }

        return $value;
    }
}