<?php

namespace App\Services\Mqtt;

use PhpMqtt\Client\Facades\MQTT;
use RuntimeException;

class MqttPublisher
{
    public function publish(string $topic, array|string $payload, bool $retain = false, ?string $connection = 'publisher'): void
    {
        $message = is_array($payload)
            ? json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES)
            : $payload;

        if ($message === false) {
            throw new RuntimeException('Failed to encode MQTT payload to JSON.');
        }

        MQTT::publish($topic, $message, $retain, $connection);

        MQTT::disconnect($connection);
    }

    public function publishReliable(string $topic, array|string $payload, int $qos = 1, bool $retain = false, ?string $connection = 'publisher'): void
    {
        $message = is_array($payload)
            ? json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES)
            : $payload;

        if ($message === false) {
            throw new \RuntimeException('Failed to encode MQTT payload to JSON.');
        }

        $mqtt = MQTT::connection($connection);
        $mqtt->publish($topic, $message, $qos, $retain);
        $mqtt->loop(true, true);
        $mqtt->disconnect();
    }
}