<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Location extends Model
{
    protected $fillable = [
        'device_id',
        'latitude',
        'longitude',
        'speed_kmph',
        'altitude_m',
        'accuracy_m',
        'visible_satellites',
        'used_satellites',
        'fix_time',
        'raw_payload',
    ];

    protected $casts = [
        'fix_time' => 'datetime',
        'raw_payload' => 'array',
    ];

    public function device(): BelongsTo
    {
        return $this->belongsTo(Device::class);
    }
}