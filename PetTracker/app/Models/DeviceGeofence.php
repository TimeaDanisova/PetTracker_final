<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class DeviceGeofence extends Model
{
    protected $fillable = [
        'device_id',
        'name',
        'description',
        'is_active',
    ];

    protected $casts = [
        'is_active' => 'boolean',
    ];

    public function device(): BelongsTo
    {
        return $this->belongsTo(Device::class);
    }
}
