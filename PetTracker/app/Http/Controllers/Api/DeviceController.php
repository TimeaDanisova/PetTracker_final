<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Device;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\DB;

class DeviceController extends Controller
{
    /**
     * Zobrazí zoznam záznamov
     * Vlastník + zdieľaní používatelia
     */
    public function index(Request $request)
    {
        $me = $request->user();

        $devices = Device::query()
            ->where(function ($q) use ($me) {
                $q->where('user_id', $me->id) // moje (owner)
                ->orWhereHas('sharedUsers', fn ($q2) => $q2->where('users.id', $me->id)); // zdieľané
            })
            ->with('settings')
            ->latest()
            ->get();

        // roly pre zdieľané obojky naraz (bez N+1 query)
        $sharedRoles = $me->sharedDevices()
            ->pluck('device_users.role', 'devices.id'); 

        return $devices->map(function ($device) use ($me, $sharedRoles) {
            $device->my_role = ($device->user_id === $me->id)
                ? 'owner'
                : ($sharedRoles[$device->id] ?? 'viewer');

            return $device;
        });
    }


    public function show(Request $request, Device $device)
    {
        $me = $request->user();

        abort_unless($device->canBeViewedBy($me), 403, 'Nemáš prístup k tomuto obojku.');

        $device->load('settings');

        $myRole = 'viewer';

        if ($device->user_id === $me->id) {
            $myRole = 'owner';
        } else {
            $pivotUser = $device->sharedUsers()
                ->where('users.id', $me->id)
                ->first();

            if ($pivotUser) {
                $myRole = $pivotUser->pivot->role; // viewer/editor
            }
        }

        return response()->json([
            'device' => $device,
            'my_role' => $myRole,
    ]);
    }

    /**
     * Aktualizuje vybraný záznam
     * Vlastník alebo zdieľaný používateľ s rolou editor
     */
    public function update(Request $request, Device $device)
    {
        abort_unless($device->canBeEditedBy($request->user()), 403, 'Nemáš právo upraviť tento obojok.');

        $data = $request->validate([
            'name' => ['nullable', 'string', 'max:255'],
        ]);

        $device->update($data);

        return $device->fresh()->load('settings');
    }

    /**
     * Odstráni vybraný záznam
     * Vymazať ho môže iba vlastník
     */
    public function destroy(Request $request, Device $device)
    {
        abort_unless($device->user_id === $request->user()->id, 403, 'Len vlastník môže zmazať obojok.');

        // zrušiť zdieľania v prípade že owner zmaže obojok
        $device->sharedUsers()->detach();

        $device->delete(); // soft delete 

        return response()->json(['message' => 'Obojok zmazaný.']);
    }

    /**
     * Aktivuje zariadenie pomocou QR kódu
     * - umožní používateľovi stať sa vlastníkom, ak zariadenie ešte nemá vlastníka
     * - zablokuje akciu, ak zariadenie vlastní niekto iný
     */
    public function activate(Request $request)
    {
        $data = $request->validate([
            'qr_code' => ['required', 'string'],
            'name' => ['nullable', 'string', 'max:255'],
        ]);

        $user = $request->user();

        $device = DB::transaction(function () use ($data, $user) {
            $device = Device::where('qr_code', $data['qr_code'])
                ->lockForUpdate()
                ->firstOrFail();

            // ak už bolo zariadenie aktivované, akciu zablokuje
            if ($device->user_id !== null) {
                abort(response()->json([
                    'message' => 'Tento obojok je už aktivovaný.'
                ], 409));
            }

            $device->update([
                'user_id' => $user->id,
                'name' => $data['name'] ?? $device->name,
                'is_active' => true,
                'activated_at' => now(),
            ]);

            $device->settings()->firstOrCreate([]);

            return $device->fresh()->load('settings');
        });

        return response()->json([
            'device' => $device,
        ], 200);
    }
}
