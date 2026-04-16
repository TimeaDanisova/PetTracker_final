<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Device;
use App\Models\DeviceGeofence;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;
use JsonException;
use stdClass;
use Throwable;

class DeviceGeofenceController extends Controller
{
    public function index(Device $device): JsonResponse
    {
        $rows = DB::select(
            "SELECT
                id,
                device_id,
                name,
                description,
                is_active,
                ST_AsGeoJSON(polygon) AS polygon,
                created_at,
                updated_at
            FROM device_geofences
            WHERE device_id = ?
            ORDER BY is_active DESC, name ASC, id ASC",
            [$device->id]
        );

        return response()->json([
            'data' => array_map(fn ($row) => $this->transformRow($row), $rows),
        ]);
    }

    public function show(Device $device, DeviceGeofence $geofence): JsonResponse
    {
        $this->assertBelongsToDevice($device, $geofence);

        return response()->json([
            'data' => $this->fetchGeofenceRowOrFail($device->id, $geofence->id),
        ]);
    }

    public function store(Request $request, Device $device): JsonResponse
    {
        $data = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'description' => ['nullable', 'string'],
            'polygon' => ['required', 'array'],
            'polygon.type' => ['required', 'in:Polygon'],
            'polygon.coordinates' => ['required', 'array'],
            'is_active' => ['sometimes', 'boolean'],
        ]);

        $polygonJson = $this->validateAndEncodePolygon($data['polygon']);

        $createdId = DB::transaction(function () use ($device, $data, $polygonJson) {
            if (!empty($data['is_active'])) {
                $device->geofences()->update(['is_active' => false]);
            }

            $idRow = DB::selectOne(
                "INSERT INTO device_geofences
                    (device_id, name, description, is_active, polygon, created_at, updated_at)
                 VALUES
                    (?, ?, ?, ?, ST_SetSRID(ST_GeomFromGeoJSON(?), 4326), NOW(), NOW())
                 RETURNING id",
                [
                    $device->id,
                    $data['name'],
                    $data['description'] ?? null,
                    !empty($data['is_active']),
                    $polygonJson,
                ]
            );

            return (int) $idRow->id;
        });

        return response()->json([
            'data' => $this->fetchGeofenceRowOrFail($device->id, $createdId),
        ], 201);
    }

    public function update(Request $request, Device $device, DeviceGeofence $geofence): JsonResponse
    {
        $this->assertBelongsToDevice($device, $geofence);

        $data = $request->validate([
            'name' => ['sometimes', 'required', 'string', 'max:120'],
            'description' => ['sometimes', 'nullable', 'string'],
            'polygon' => ['sometimes', 'required', 'array'],
            'polygon.type' => ['sometimes', 'required', 'in:Polygon'],
            'polygon.coordinates' => ['sometimes', 'required', 'array'],
            'is_active' => ['sometimes', 'boolean'],
        ]);

        $polygonJson = null;
        if (array_key_exists('polygon', $data)) {
            $polygonJson = $this->validateAndEncodePolygon($data['polygon']);
        }

        DB::transaction(function () use ($device, $geofence, $data, $polygonJson) {
            if (($data['is_active'] ?? false) === true) {
                $device->geofences()
                    ->where('id', '!=', $geofence->id)
                    ->update(['is_active' => false]);
            }

            $sets = [];
            $bindings = [];

            if (array_key_exists('name', $data)) {
                $sets[] = 'name = ?';
                $bindings[] = $data['name'];
            }

            if (array_key_exists('description', $data)) {
                $sets[] = 'description = ?';
                $bindings[] = $data['description'];
            }

            if (array_key_exists('is_active', $data)) {
                $sets[] = 'is_active = ?';
                $bindings[] = $data['is_active'];
            }

            if ($polygonJson !== null) {
                $sets[] = 'polygon = ST_SetSRID(ST_GeomFromGeoJSON(?), 4326)';
                $bindings[] = $polygonJson;
            }

            if (empty($sets)) {
                return;
            }

            $sets[] = 'updated_at = NOW()';
            $bindings[] = $geofence->id;

            DB::update(
                'UPDATE device_geofences SET ' . implode(', ', $sets) . ' WHERE id = ?',
                $bindings
            );
        });

        return response()->json([
            'data' => $this->fetchGeofenceRowOrFail($device->id, $geofence->id),
        ]);
    }

    public function destroy(Device $device, DeviceGeofence $geofence): JsonResponse
    {
        $this->assertBelongsToDevice($device, $geofence);

        $geofence->delete();

        return response()->json([
            'success' => true,
        ]);
    }

    public function activate(Device $device, DeviceGeofence $geofence): JsonResponse
    {
        $this->assertBelongsToDevice($device, $geofence);

        DB::transaction(function () use ($device, $geofence) {
            $device->geofences()->update(['is_active' => false]);
            $geofence->update(['is_active' => true]);
        });

        return response()->json([
            'success' => true,
            'data' => $this->fetchGeofenceRowOrFail($device->id, $geofence->id),
        ]);
    }

    private function assertBelongsToDevice(Device $device, DeviceGeofence $geofence): void
    {
        abort_unless($geofence->device_id === $device->id, 404);
    }

    private function fetchGeofenceRowOrFail(int $deviceId, int $geofenceId): array
    {
        $row = DB::selectOne(
            "SELECT
                id,
                device_id,
                name,
                description,
                is_active,
                ST_AsGeoJSON(polygon) AS polygon,
                created_at,
                updated_at
            FROM device_geofences
            WHERE device_id = ? AND id = ?
            LIMIT 1",
            [$deviceId, $geofenceId]
        );

        abort_unless($row !== null, 404);

        return $this->transformRow($row);
    }

    private function transformRow(stdClass $row): array
    {
        return [
            'id' => (int) $row->id,
            'device_id' => (int) $row->device_id,
            'name' => $row->name,
            'description' => $row->description,
            'is_active' => $this->toBool($row->is_active),
            'polygon' => $this->decodePolygon($row->polygon),
            'created_at' => $row->created_at,
            'updated_at' => $row->updated_at,
        ];
    }

    private function decodePolygon(mixed $polygon): mixed
    {
        if (is_array($polygon)) {
            return $polygon;
        }

        if (is_object($polygon)) {
            return (array) $polygon;
        }

        if (is_string($polygon) && $polygon !== '') {
            try {
                return json_decode($polygon, true, 512, JSON_THROW_ON_ERROR);
            } catch (JsonException) {
                return $polygon;
            }
        }

        return $polygon;
    }

    private function validateAndEncodePolygon(array $polygon): string
    {
        try {
            $polygonJson = json_encode($polygon, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            throw ValidationException::withMessages([
                'polygon' => ['Polygon sa nepodarilo zakódovať do JSON.'],
            ]);
        }

        try {
            $check = DB::selectOne(
                "SELECT
                    ST_GeometryType(geom) AS geometry_type,
                    ST_IsValid(geom) AS valid,
                    ST_IsValidReason(geom) AS reason
                 FROM (
                    SELECT ST_SetSRID(ST_GeomFromGeoJSON(?), 4326) AS geom
                 ) g",
                [$polygonJson]
            );
        } catch (Throwable) {
            throw ValidationException::withMessages([
                'polygon' => ['Polygon má neplatnú GeoJSON štruktúru.'],
            ]);
        }

        if (($check->geometry_type ?? null) !== 'ST_Polygon') {
            throw ValidationException::withMessages([
                'polygon' => ['Podporovaný je iba typ Polygon.'],
            ]);
        }

        if (!$this->toBool($check->valid ?? false)) {
            throw ValidationException::withMessages([
                'polygon' => ['Polygon je neplatný: ' . ($check->reason ?? 'Unknown reason')],
            ]);
        }

        return $polygonJson;
    }

    private function toBool(mixed $value): bool
    {
        return in_array($value, [true, 1, '1', 't', 'true'], true);
    }
}