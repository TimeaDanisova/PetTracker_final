<?php

namespace App\Services\Mqtt;

use PhpMqtt\Client\Facades\MQTT;
use RuntimeException;

class MqttPublisher
{
    public function subscribeAll($mqtt, callable $handler): void
    {
        $mqtt->subscribe(TopicBuilder::telemetryWildcard(), $handler, 0);
        $mqtt->subscribe(TopicBuilder::statusWildcard(), $handler, 0);
        $mqtt->subscribe(TopicBuilder::commandAckWildcard(), $handler, 0);
        $mqtt->subscribe(TopicBuilder::locationAckWildcard(), $handler, 0);
    }
}