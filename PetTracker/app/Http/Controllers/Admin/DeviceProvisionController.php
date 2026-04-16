<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\Device;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use SimpleSoftwareIO\QrCode\Facades\QrCode;

class DeviceProvisionController extends Controller
{
    // POST /api/admin/devices/provision
    public function store(Request $request)
    {
        $data = $request->validate([
            'name' => ['nullable', 'string', 'max:255'],
        ]);

        $qrPlain = Str::random(32);
        $deviceKeyPlain = Str::random(40);

        $device = Device::create([
            'user_id' => null,
            'name' => $data['name'] ?? null,
            'qr_code' => $qrPlain,
            'device_key_hash' => Hash::make($deviceKeyPlain),
            'is_active' => false,
            'activated_at' => null,
        ]);

        $device->settings()->create([]);

        $png = QrCode::format('png')
            ->size(500)
            ->margin(1)
            ->errorCorrection('H')
            ->generate($qrPlain);

        return response($png, 201, [
            'Content-Type' => 'image/png',
            'Content-Disposition' => 'attachment; filename="device-' . $device->id . '-qr.png"',
            'X-Device-Id' => (string) $device->id,
            'X-Device-Key' => $deviceKeyPlain,
            'X-QR-Code' => $qrPlain,
            'Cache-Control' => 'no-store, no-cache, must-revalidate, max-age=0',
            'Pragma' => 'no-cache',
        ]);
    }
}