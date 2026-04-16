<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;

class PushTokenController extends Controller
{
    public function store(Request $request)
    {
        $data = $request->validate([
            'token' => ['required','string','max:4096'],
            'platform' => ['nullable','in:android,ios,web'],
            'device_name' => ['nullable','string','max:255'],
        ]);

        $user = $request->user();

        $token = $user->pushTokens()->updateOrCreate(
            ['token' => $data['token']],
            [
                'platform' => $data['platform'] ?? null,
                'device_name' => $data['device_name'] ?? null,
                'last_seen_at' => now(),
            ]
        );

        return response()->json(['message' => 'Token uložený.', 'id' => $token->id], 201);
    }

    public function destroy(Request $request)
    {
        $data = $request->validate([
            'token' => ['required','string','max:4096'],
        ]);

        $request->user()->pushTokens()->where('token', $data['token'])->delete();

        return response()->json(['message' => 'Token odstránený.']);
    }
}
