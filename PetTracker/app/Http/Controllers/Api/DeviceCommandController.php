<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Jobs\SendDeviceCommand;
use App\Models\DeviceCommand;
use Illuminate\Http\Request;
use Illuminate\Support\Str;

class DeviceCommandController extends Controller
{
    public function store(Request $request, int $deviceId)
    {
        $validated = $request->validate([
            'command' => ['required', 'string', 'max:100'],
            'data' => ['nullable', 'array'],
        ]);

        $deviceCommand = DeviceCommand::create([
            'request_id' => (string) Str::uuid(),
            'device_id' => $deviceId,
            'command' => $validated['command'],
            'data' => $validated['data'] ?? [],
            'status' => 'queued',
            'issued_at' => now(),
            'requested_by_user_id' => optional($request->user())->id,
        ]);

        SendDeviceCommand::dispatch($deviceCommand->id);

        return response()->json([
            'success' => true,
            'command_id' => $deviceCommand->request_id,
            'status' => $deviceCommand->status,
            'device_id' => $deviceCommand->device_id,
            'command' => $deviceCommand->command,
            'issued_at' => $deviceCommand->issued_at?->toISOString(),
        ], 202);
    }

    public function show(string $requestId)
    {
        $deviceCommand = DeviceCommand::where('request_id', $requestId)->firstOrFail();

        return response()->json([
            'success' => true,
            'data' => [
                'command_id' => $deviceCommand->request_id,
                'device_id' => $deviceCommand->device_id,
                'command' => $deviceCommand->command,
                'status' => $deviceCommand->status,
                'result' => $deviceCommand->result,
                'error_message' => $deviceCommand->error_message,
                'issued_at' => $deviceCommand->issued_at?->toISOString(),
                'published_at' => $deviceCommand->published_at?->toISOString(),
                'acknowledged_at' => $deviceCommand->acknowledged_at?->toISOString(),
            ],
        ]);
    }
}