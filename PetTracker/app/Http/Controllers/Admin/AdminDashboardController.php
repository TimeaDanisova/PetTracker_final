<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Device;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use SimpleSoftwareIO\QrCode\Facades\QrCode;
use Barryvdh\DomPDF\Facade\Pdf;

class AdminDashboardController extends Controller
{
    public function index()
    {
        $devices = Device::query()
            ->latest('id')
            ->paginate(20);

        return view('admin.dashboard', compact('devices'));
    }

    public function storeDevice(Request $request)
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

        return redirect()
            ->route('admin.dashboard')
            ->with('success', "Zariadenie #{$device->id} bolo vytvorené.")
            ->with('new_device_id', $device->id)
            ->with('new_device_key', $deviceKeyPlain)
            ->with('new_qr_code', $qrPlain);
    }

    public function downloadQr(Device $device)
    {
        abort_if(empty($device->qr_code), 404, 'QR kód pre zariadenie neexistuje.');

        $png = QrCode::format('png')
            ->size(400)
            ->margin(1)
            ->errorCorrection('H')
            ->generate($device->qr_code);

        return response($png, 200, [
            'Content-Type' => 'image/png',
            'Content-Disposition' => 'attachment; filename="device-' . $device->id . '-qr.png"',
            'Cache-Control' => 'no-store, no-cache, must-revalidate, max-age=0',
            'Pragma' => 'no-cache',
        ]);
    }

    public function downloadPdf(Device $device)
    {
        abort_if(empty($device->qr_code), 404, 'QR kód pre zariadenie neexistuje.');

        $qrPng = QrCode::format('png')
            ->size(500)
            ->margin(1)
            ->errorCorrection('H')
            ->generate($device->qr_code);

        $qrBase64 = base64_encode($qrPng);

        $pdf = Pdf::loadView('admin.device-pdf', [
            'device' => $device,
            'qrBase64' => $qrBase64,
        ])->setPaper('a4', 'portrait');

        return $pdf->download('device-' . $device->id . '-activation.pdf');
    }

    public function viewPdf(Device $device)
    {
        abort_if(empty($device->qr_code), 404, 'QR kód pre zariadenie neexistuje.');

        $qrPng = QrCode::format('png')
            ->size(500)
            ->margin(1)
            ->errorCorrection('H')
            ->generate($device->qr_code);

        $qrBase64 = base64_encode($qrPng);

        $pdf = Pdf::loadView('admin.device-pdf', [
            'device' => $device,
            'qrBase64' => $qrBase64,
        ])->setPaper('a4', 'portrait');

        return $pdf->stream('device-' . $device->id . '-activation.pdf');
    }
}