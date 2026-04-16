<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Device;
use App\Models\User;
use Illuminate\Http\Request;

class DeviceShareController extends Controller
{
    
    public function index(Request $request, Device $device)
    {
        abort_unless($device->user_id === $request->user()->id, 403, 'Len vlastník vidí zdieľania.');

        return $device->sharedUsers()->get(['users.id','users.name','users.email','device_users.role']);
    }

    
    public function store(Request $request, Device $device)
    {
        abort_unless($device->user_id === $request->user()->id, 403, 'Len vlastník môže zdieľať.');

        $data = $request->validate([
            'email' => ['required','email'],
            'role' => ['nullable','in:viewer,editor'],
        ]);

        $user = User::where('email', $data['email'])->first();

        if (! $user) {
            return response()->json(['message' => 'Používateľ s týmto emailom neexistuje.'], 404);
        }

        if ($user->id === $request->user()->id) {
            return response()->json(['message' => 'Nemá zmysel zdieľať sám so sebou.'], 422);
        }

        $device->sharedUsers()->syncWithoutDetaching([
            $user->id => ['role' => $data['role'] ?? 'viewer']
        ]);

        return response()->json(['message' => 'Zdieľanie pridané.']);
    }


    public function update(Request $request, Device $device, User $user)
    {
        abort_unless($device->user_id === $request->user()->id, 403, 'Len vlastník môže meniť práva.');

        $data = $request->validate([
            'role' => ['required','in:viewer,editor'],
        ]);

        // over, že zdieľanie existuje
        abort_unless($device->sharedUsers()->where('users.id', $user->id)->exists(), 404, 'Zdieľanie neexistuje.');

        $device->sharedUsers()->updateExistingPivot($user->id, ['role' => $data['role']]);

        return response()->json(['message' => 'Rola upravená.']);
    }


    public function destroy(Request $request, Device $device, User $user)
    {
        abort_unless($device->user_id === $request->user()->id, 403, 'Len vlastník môže zrušiť zdieľanie.');

        $device->sharedUsers()->detach($user->id);

        return response()->json(['message' => 'Zdieľanie odstránené.']);
    }

    public function leave(Request $request, Device $device)
    {
        $me = $request->user();

        // owner neodchádza; owner môže zmazať device alebo zrušiť share konkrétnemu userovi
        if ($device->user_id === $me->id) {
            return response()->json(['message' => 'Vlastník nemôže odísť.'], 422);
        }

        // ak user nie je zdieľaný, nič nerob
        $device->sharedUsers()->detach($me->id);

        return response()->json(['message' => 'Odstránené zo zdieľaní.']);
    }
}