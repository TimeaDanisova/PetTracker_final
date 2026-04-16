<?php

namespace App\Jobs;

use App\Models\DeviceCommand;
use App\Services\Mqtt\MqttPublisher;
use App\Services\Mqtt\TopicBuilder;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\SerializesModels;
use Throwable;

class SendDeviceCommand implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable, SerializesModels;

    public int $tries = 3;

    public function __construct(public int $deviceCommandId)
    {
    }

    public function handle(MqttPublisher $mqttPublisher, TopicBuilder $topicBuilder): void
    {
        $deviceCommand = DeviceCommand::findOrFail($this->deviceCommandId);

        $payload = [
            'request_id' => $deviceCommand->request_id,
            'issued_at' => optional($deviceCommand->issued_at)->toISOString(),
            'command' => $deviceCommand->command,
            'data' => $deviceCommand->data ?? [],
        ];

        $topic = $topicBuilder->command((string) $deviceCommand->device_id);

        $mqttPublisher->publishReliable(
            topic: $topic,
            payload: json_encode($payload, JSON_UNESCAPED_SLASHES),
            qos: 1,
            retain: false,
        );

        $deviceCommand->update([
            'status' => 'published',
            'published_at' => now(),
            'mqtt_payload' => $payload,
            'error_message' => null,
        ]);
    }

    public function failed(\Throwable $e): void
    {
        logger()->error('SendDeviceCommand failed', [
            'deviceCommandId' => $this->deviceCommandId ?? null,
            'error' => $e->getMessage(),
        ]);

        $deviceCommand = \App\Models\DeviceCommand::find($this->deviceCommandId);

        if ($deviceCommand) {
            $deviceCommand->update([
                'status' => 'failed',
                'error_message' => $e->getMessage(),
            ]);
        }
    }
}