<!DOCTYPE html>
<html lang="sk">
<head>
    <meta charset="UTF-8">
    <title>PetTracker - aktivačný QR kód</title>
    <style>
        body {
            font-family: DejaVu Sans, sans-serif;
            color: #111;
            margin: 40px;
        }

        .title {
            font-size: 24px;
            font-weight: bold;
            margin-bottom: 8px;
        }

        .subtitle {
            font-size: 14px;
            margin-bottom: 24px;
            color: #444;
        }

        .box {
            border: 1px solid #ccc;
            padding: 24px;
            border-radius: 8px;
        }

        .qr {
            text-align: center;
            margin: 24px 0;
        }

        .qr img {
            width: 280px;
            height: 280px;
        }

        .info {
            margin-top: 20px;
            font-size: 14px;
            line-height: 1.6;
        }

        .device-meta {
            margin-bottom: 16px;
            font-size: 14px;
        }
    </style>
</head>
<body>
    <div class="title">PetTracker - aktivačný QR kód</div>

    <div>
        <div class="device-meta">
            <strong>Názov zariadenia:</strong> {{ $device->name ?: '—' }}<br>
        </div>

        <div class="qr">
            <img src="data:image/png;base64,{{ $qrBase64 }}" alt="QR kód">
        </div>

        <div class="info">
            <p><strong>Pokyny:</strong></p>
            <p>Stiahnite a nainštalujte aplikáciu PetTracker z adresy: <a href="https://bakalarka.sk/download/pettracker-android">https://bakalarka.sk/download/pettracker-android</a></p>
            <p>Zaregistrujte sa v aplikácii PetTracker.</p>
            <p>Naskenujte tento QR kód v aplikácii PetTracker za účelom aktivácie zariadenia.</p>
            <p>Tento QR kód je určený pre aktivačný proces zariadenia.</p>
            <p>Po úspešnej aktivácii zariadenia už nie je určený na ďalšie použitie.</p>
        </div>
    </div>
</body>
</html>