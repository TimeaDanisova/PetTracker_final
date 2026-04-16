<?php

namespace App\Services\Mqtt;

class TopicBuilder
{
    public function command(string $deviceId): string
    {
        return "pettracker/devices/{$deviceId}/cmd";
    }

    public function telemetry(string $deviceId): string
    {
        return "pettracker/devices/{$deviceId}/telemetry";
    }

    public function status(string $deviceId): string
    {
        return "pettracker/devices/{$deviceId}/status";
    }

    public function commandAck(string $deviceId): string
    {
        return "pettracker/devices/{$deviceId}/cmd/ack";
    }

    public function location(string $deviceId): string
    {
        return "pettracker/devices/{$deviceId}/location";
    }

    public function telemetryWildcard(): string
    {
        return 'pettracker/devices/+/telemetry';
    }

    public function statusWildcard(): string
    {
        return 'pettracker/devices/+/status';
    }

    public function commandAckWildcard(): string
    {
        return 'pettracker/devices/+/cmd/ack';
    }

    public function locationWildcard(): string
    {
        return 'pettracker/devices/+/location';
    }
}