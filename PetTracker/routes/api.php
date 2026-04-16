<?php

use Illuminate\Support\Facades\Route;
use Illuminate\Http\Request;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\DeviceController;
use App\Http\Controllers\Api\DeviceShareController;
use App\Http\Controllers\Api\LocationController;
use App\Http\Controllers\Api\Admin\DeviceProvisionController;
use App\Http\Controllers\Api\DeviceLocationController;
use App\Http\Controllers\Api\DeviceSettingController;
use App\Http\Controllers\Api\DeviceEventController;
use App\Http\Controllers\Api\PushTokenController;
use App\Http\Controllers\Api\ActivityController;
use App\Http\Controllers\Api\PasswordController;
use App\Services\Mqtt\MqttPublisher;
use App\Services\Mqtt\TopicBuilder;
use App\Jobs\SendDeviceCommand;
use App\Http\Controllers\Api\DeviceCommandController;
use App\Http\Controllers\Api\DeviceGeofenceController;



/*
|--------------------------------------------------------------------------
| Otestovanie spojenia s API cez HTTP
|--------------------------------------------------------------------------
*/
Route::get('/testConnection', function () {
    return response('', 200);
});



/*
|--------------------------------------------------------------------------
| Autentifikácia
|--------------------------------------------------------------------------
*/
Route::post('/register', [AuthController::class, 'register']);
Route::post('/login', [AuthController::class, 'login']);

// zabudnuté heslo + reset 
Route::post('/forgot-password', [PasswordController::class, 'forgot']);
Route::post('/reset-password', [PasswordController::class, 'reset']);


/*
|--------------------------------------------------------------------------
| Chránené routy (používateľ musí byť prihlásený)
|--------------------------------------------------------------------------
*/
Route::middleware('auth:sanctum')->group(function () {
    Route::post('/logout', [AuthController::class, 'logout']);
    Route::get('/me', [AuthController::class, 'me']);

    // aktivácia obojka pomocou QR kódu
    Route::post('/devices/activate', [DeviceController::class, 'activate']);


    // detail obojka
    Route::get('/devices/{device}', [DeviceController::class, 'show']);
    Route::get('/devices', [DeviceController::class, 'index']);
    Route::patch('/devices/{device}', [DeviceController::class, 'update']);

    //GEOFENCE
    Route::get('/devices/{device}/geofences', [DeviceGeofenceController::class, 'index']);
    Route::post('/devices/{device}/geofences', [DeviceGeofenceController::class, 'store']);
    Route::get('/devices/{device}/geofences/{geofence}', [DeviceGeofenceController::class, 'show']);
    Route::patch('/devices/{device}/geofences/{geofence}', [DeviceGeofenceController::class, 'update']);
    Route::delete('/devices/{device}/geofences/{geofence}', [DeviceGeofenceController::class, 'destroy']);
    Route::post('/devices/{device}/geofences/{geofence}/activate', [DeviceGeofenceController::class, 'activate']);

    // zdieľanie obojka
    Route::get('/devices/{device}/shares', [DeviceShareController::class, 'index']);
    Route::post('/devices/{device}/shares', [DeviceShareController::class, 'store']);
    Route::patch('/devices/{device}/shares/{user}', [DeviceShareController::class, 'update']);
    Route::delete('/devices/{device}/shares/{user}', [DeviceShareController::class, 'destroy']);
    Route::delete('/devices/{device}/leave', [DeviceShareController::class, 'leave']);

    // settings obojka
    Route::get('/devices/{device}/settings', [DeviceSettingController::class, 'show']);
    Route::put('/devices/{device}/settings', [DeviceSettingController::class, 'update']);
    Route::patch('/devices/{device}/settings', [DeviceSettingController::class, 'update']);

    // história polohy
    Route::get('/devices/{device}/locations', [DeviceLocationController::class, 'index']);
    Route::get('/devices/{device}/locations/latest', [DeviceLocationController::class, 'latest']);

    // udalosti obojka (geofence enter/exit)
    Route::get('/devices/{device}/events', [DeviceEventController::class, 'index']);

    // push tokens FCM (geofence)
    Route::post('/push-tokens', [PushTokenController::class, 'store']);
    Route::delete('/push-tokens', [PushTokenController::class, 'destroy']);

    // analýza aktivity
    Route::get('/devices/{device}/activity/day', [ActivityController::class, 'day']);
    Route::get('/devices/{device}/activity/week', [ActivityController::class, 'week']);
    Route::get('/devices/{device}/activity/month', [ActivityController::class, 'month']);

    
    // MQTT 
    Route::post('/devices/{device}/command', [DeviceCommandController::class, 'store']);
    Route::get('/device-commands/{requestId}', [DeviceCommandController::class, 'show']);

    
});
