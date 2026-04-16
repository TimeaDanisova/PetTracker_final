<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;

class Device extends Model
{
    use HasFactory;

    protected $fillable = [
        'user_id',
        'name',
        'qr_code',
        'device_key_hash',
        'is_active',
        'activated_at',
        'last_seen_at',
        'last_latitude',
        'last_longitude',
        'last_location_at',
        'battery_percentage',
        'geofence_last_checked_at',
    ];

    protected $casts = [
        'is_active' => 'boolean',
        'activated_at' => 'datetime',
        'last_seen_at' => 'datetime',
        'last_location_at' => 'datetime',
        'geofence_last_checked_at' => 'datetime',
        'last_latitude' => 'decimal:7',
        'last_longitude' => 'decimal:7',
        'battery_percentage' => 'integer'
    ];

    protected $hidden = [
        'qr_code',
        'device_key_hash',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function settings(): HasOne
    {
        return $this->hasOne(DeviceSetting::class);
    }

    public function locations(): HasMany
    {
        return $this->hasMany(Location::class);
    }

    public function sharedUsers(): BelongsToMany
    {
        return $this->belongsToMany(User::class, 'device_users')
            ->withPivot('role')
            ->withTimestamps();
    }

    public function events(): HasMany
    {
        return $this->hasMany(DeviceEvent::class);
    }

    public function canBeViewedBy(?User $user): bool
    {
        if (!$user) {
            return false;
        }

        if ($this->user_id === $user->id) {
            return true;
        }

        return $this->sharedUsers()->where('users.id', $user->id)->exists();
    }

    public function canBeEditedBy(?User $user): bool
    {
        if (!$user) {
            return false;
        }

        if ($this->user_id === $user->id) {
            return true;
        }

        return $this->sharedUsers()
            ->where('users.id', $user->id)
            ->wherePivot('role', 'editor')
            ->exists();
    }

    public function geofences(): HasMany
    {
        return $this->hasMany(DeviceGeofence::class);
    }

    public function activeGeofence(): HasOne
    {
        return $this->hasOne(DeviceGeofence::class)->where('is_active', true);
    }
}