<?php


// TOTO ZMAZAT 
namespace App\Console\Commands;

use App\Models\Device;
use App\Services\LocationIngestService;
use Illuminate\Console\Command;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Log;
use PhpMqtt\Client\MqttClient;
use PhpMqtt\Client\ConnectionSettings;

class MqttSubscribeLocations extends Command
{
    protected $signature = 'mqtt:subscribe-locations';
    protected $description = 'Subscribe to devices/+/location and ingest GPS updates';

    public function handle(LocationIngestService $ingest): int
    {
        $host = env('MQTT_HOST', '127.0.0.1');  # ZMENIT POTOM
        $port = (int) env('MQTT_PORT', 1883);
        $username = env('MQTT_USER', null);
        $password = env('MQTT_PASS', null);
        $clientId = env('MQTT_CLIENT_ID', 'laravel-pettracker-subscriber');

        $useTls = filter_var(env('MQTT_TLS', false), FILTER_VALIDATE_BOOLEAN);

        $connectionSettings = (new ConnectionSettings)
            ->setUsername($username)
            ->setPassword($password)
            ->setUseTls($useTls)
            ->setTlsSelfSignedAllowed(true)
            ->setKeepAliveInterval(30)
            ->setConnectTimeout(10);

        $mqtt = new MqttClient($host, $port, $clientId);

        $this->info("Connecting to MQTT broker {$host}:{$port} ...");
        $mqtt->connect($connectionSettings, true);
        $this->info("Connected. Subscribing...");

        // devices/{id}/location
        $mqtt->subscribe('devices/+/location', function (string $topic, string $message) use ($ingest) {
            try {
                // topic = devices/5/location
                $parts = explode('/', $topic);
                $deviceId = isset($parts[1]) ? (int) $parts[1] : null;
                if (! $deviceId) return;

                $payload = json_decode($message, true);
                if (!is_array($payload)) return;

                $lat = isset($payload['lat']) ? (float)$payload['lat'] : null;
                $lng = isset($payload['lng']) ? (float)$payload['lng'] : null;

                if ($lat === null || $lng === null) return;

                
                // teraz ale sa device key pouziva ako MQTT username/password 

                $device = Device::query()->find($deviceId);
                if (! $device) return;


                $now = isset($payload['ts'])
                    ? Carbon::createFromTimestamp((int)$payload['ts'], 'UTC')
                    : now();

                $ingest->ingest($device, $lat, $lng, $now);
            } catch (\Throwable $e) {
                Log::error('MQTT ingest error', [
                    'topic' => $topic,
                    'error' => $e->getMessage(),
                ]);
            }
        }, 0);

        
        $mqtt->loop(true);

        return Command::SUCCESS;
    }
}