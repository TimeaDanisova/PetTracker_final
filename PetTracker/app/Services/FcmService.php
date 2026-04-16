<?php

namespace App\Services;
// TOTO ZMAZAT ak flutter nebude pindat
use Kreait\Firebase\Messaging\CloudMessage;
use Kreait\Firebase\Messaging\Notification;
use Kreait\Laravel\Firebase\Facades\Firebase;

class FcmService
{
    public function sendToTokens(array $tokens, string $title, string $body, array $data = []): void
    {
        $tokens = array_values(array_unique(array_filter($tokens)));
        if (empty($tokens)) return;

        $messaging = Firebase::messaging();

        // FCM data musia byť stringy
        $data = array_map('strval', $data);

        $message = CloudMessage::new()
            ->withNotification(Notification::create($title, $body))
            ->withData($data);

        $messaging->sendMulticast($message, $tokens);
    }
}
