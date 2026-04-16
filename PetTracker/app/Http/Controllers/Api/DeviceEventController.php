<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Device;
use Illuminate\Http\Request;

class DeviceEventController extends Controller
{

    public function index(Request $request, Device $device)
    {
        abort_unless($device->canBeViewedBy($request->user()), 403, 'Nemáš prístup k tomuto obojku.');

        $data = $request->validate([
            'type' => ['nullable', 'string', 'max:50'],   // napr. geofence_exit
            'from' => ['nullable', 'date'],
            'to' => ['nullable', 'date'],
            'limit' => ['nullable', 'integer', 'min:1', 'max:200'],
        ]);

        $limit = $data['limit'] ?? 50;

        $q = $device->events()->newQuery();

        if (!empty($data['type'])) {
            $q->where('type', $data['type']);
        }
        if (!empty($data['from'])) {
            $q->where('created_at', '>=', $data['from']);
        }
        if (!empty($data['to'])) {
            $q->where('created_at', '<=', $data['to']);
        }

        $events = $q->orderBy('created_at', 'desc')
            ->limit($limit)
            ->get(['id','type','message','latitude','longitude','data','created_at']);

        return response()->json([
            'device_id' => $device->id,
            'count' => $events->count(),
            'events' => $events,
        ]);
    }
}
