<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class DeviceSetting extends Model
{
    use HasFactory;

    protected $fillable = [
        'device_id',
        'telemetry_interval_seconds',
        'gps_poll_interval_seconds',
        'alerts_enabled',
        'geofence_enabled',
    ];

    protected $casts = [
        'alerts_enabled' => 'boolean',
        'geofence_enabled' => 'boolean',
    ];

    public function device(): BelongsTo
    {
        return $this->belongsTo(Device::class);
    }
}