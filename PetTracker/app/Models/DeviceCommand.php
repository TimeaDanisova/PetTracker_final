<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class DeviceCommand extends Model
{
    protected $fillable = [
        'request_id',
        'device_id',
        'command',
        'data',
        'status',
        'result',
        'error_message',
        'issued_at',
        'published_at',
        'acknowledged_at',
        'mqtt_payload',
        'ack_payload',
        'requested_by_user_id',
    ];

    protected $casts = [
        'data' => 'array',
        'mqtt_payload' => 'array',
        'ack_payload' => 'array',
        'issued_at' => 'datetime',
        'published_at' => 'datetime',
        'acknowledged_at' => 'datetime',
    ];
}