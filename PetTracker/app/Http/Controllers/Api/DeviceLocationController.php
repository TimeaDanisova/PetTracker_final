<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Device;
use Illuminate\Http\Request;

class DeviceLocationController extends Controller
{
    /**
     * 
     * História poloh (vlastník + zdielaní) 
     */
    public function index(Request $request, Device $device)
    {
        abort_unless($device->canBeViewedBy($request->user()), 403, 'Nemáš prístup k tomuto obojku.');

        $data = $request->validate([
            'from'  => ['nullable', 'date'],
            'to'    => ['nullable', 'date'],
            'limit' => ['nullable', 'integer', 'min:1', 'max:500'],
        ]);

        $limit = $data['limit'] ?? 200;

        $q = $device->locations()->newQuery();

        if (!empty($data['from'])) {
            $q->where('created_at', '>=', $data['from']);
        }

        if (!empty($data['to'])) {
            $q->where('created_at', '<=', $data['to']);
        }

        $locations = $q->orderBy('created_at', 'desc')
            ->limit($limit)
            ->get(['id', 'latitude', 'longitude', 'created_at'])
            ->reverse()
            ->values();

        return response()->json([
            'device_id' => $device->id,
            'count' => $locations->count(),
            'locations' => $locations,
        ]);
    }

    // história vs. posledná poloha
    public function latest(Request $request, Device $device)
    {
        abort_unless($device->canBeViewedBy($request->user()), 403, 'Nemáš prístup k tomuto obojku.');

        $last = $device->locations()
            ->latest('created_at')
            ->first(['id', 'latitude', 'longitude', 'created_at']);

        return response()->json([
            'device_id' => $device->id,
            'latest' => $last,
        ]);
    }
}
