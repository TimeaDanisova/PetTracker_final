<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class DeviceEvent extends Model
{
    use HasFactory;

    protected $fillable = [
        'device_id','type','message','latitude','longitude','data',
    ];

    protected $casts = [
        'data' => 'array',
    ];

    public function device()
    {
        return $this->belongsTo(Device::class);
    }
}
