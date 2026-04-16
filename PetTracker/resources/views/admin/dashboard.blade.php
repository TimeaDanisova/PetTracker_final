<!DOCTYPE html>
<html lang="sk">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Admin dashboard</title>
    <style>
        body {
            font-family: Arial, sans-serif;
            background: #f9fafb;
            margin: 0;
            color: #111827;
        }
        .container {
            max-width: 1200px;
            margin: 0 auto;
            padding: 24px;
        }
        .topbar {
            display: flex;
            justify-content: space-between;
            align-items: center;
            gap: 16px;
            margin-bottom: 24px;
        }
        .card {
            background: white;
            border-radius: 12px;
            padding: 20px;
            box-shadow: 0 8px 24px rgba(0,0,0,.06);
            margin-bottom: 24px;
        }
        h1, h2 {
            margin-top: 0;
        }
        form.inline {
            display: inline;
        }
        input[type="text"] {
            width: 100%;
            box-sizing: border-box;
            padding: 10px;
            border: 1px solid #d1d5db;
            border-radius: 8px;
            margin-bottom: 12px;
        }
        button, .btn {
            display: inline-block;
            padding: 10px 14px;
            border-radius: 8px;
            border: 0;
            background: #111827;
            color: white;
            text-decoration: none;
            cursor: pointer;
            font-size: 14px;
        }
        .btn-secondary {
            background: #2563eb;
        }
        .success {
            background: #dcfce7;
            color: #166534;
            border: 1px solid #bbf7d0;
            padding: 12px;
            border-radius: 8px;
            margin-bottom: 16px;
        }
        .info {
            background: #eff6ff;
            color: #1d4ed8;
            border: 1px solid #bfdbfe;
            padding: 12px;
            border-radius: 8px;
            margin-top: 12px;
        }
        table {
            width: 100%;
            border-collapse: collapse;
        }
        th, td {
            text-align: left;
            padding: 12px;
            border-bottom: 1px solid #e5e7eb;
            vertical-align: top;
        }
        th {
            background: #f3f4f6;
        }
        .muted {
            color: #6b7280;
            font-size: 13px;
        }
        .actions {
            display: flex;
            gap: 8px;
            flex-wrap: wrap;
        }
        .pagination {
            margin-top: 16px;
        }
    </style>
</head>
<body>
<div class="container">
    <div class="topbar">
        <div>
            <h1>PetTracker admin dashboard</h1>
            <div class="muted">Prihlásený: {{ auth()->user()->email }}</div>
        </div>

        <form class="inline" method="POST" action="{{ route('admin.logout') }}">
            @csrf
            <button type="submit">Odhlásiť sa</button>
        </form>
    </div>

    <div class="card">
        <h2>Vytvoriť nové zariadenie</h2>

        @if (session('success'))
            <div class="success">
                {{ session('success') }}
            </div>
        @endif

        @if ($errors->any())
            <div class="success" style="background:#fee2e2;color:#991b1b;border-color:#fecaca;">
                {{ $errors->first() }}
            </div>
        @endif

        <form method="POST" action="{{ route('admin.devices.store') }}">
            @csrf

            <label for="name">Názov zariadenia</label>
            <input id="name" type="text" name="name" value="{{ old('name') }}" placeholder="Názov zariadenia">

            <button type="submit">Vytvoriť zariadenie</button>
        </form>

        @if (session('new_device_id'))
            <div class="info">
                <div><strong>ID zariadenia:</strong> {{ session('new_device_id') }}</div>
                <div><strong>Device key:</strong> {{ session('new_device_key') }}</div>
                <div><strong>QR plaintext:</strong> {{ session('new_qr_code') }}</div>
                <div style="margin-top:10px;">
                    <a class="btn btn-secondary" href="{{ route('admin.devices.qr', session('new_device_id')) }}">
                        Stiahnuť QR PNG pre nové zariadenie
                    </a>
                </div>
            </div>
        @endif
    </div>

    <div class="card">
        <h2>Zariadenia</h2>

        <table>
            <thead>
                <tr>
                    <th>ID</th>
                    <th>Názov</th>
                    <th>Aktívne</th>
                    <th>Vlastník</th>
                    <th>Vytvorené</th>
                    <th>Akcie</th>
                </tr>
            </thead>
            <tbody>
            @forelse ($devices as $device)
                <tr>
                    <td>{{ $device->id }}</td>
                    <td>{{ $device->name ?: '—' }}</td>
                    <td>{{ $device->is_active ? 'Áno' : 'Nie' }}</td>
                    <td>{{ $device->user_id ?: '—' }}</td>
                    <td>{{ $device->created_at?->format('d.m.Y H:i') }}</td>
                    <td>
                        <div class="actions">
                            <a class="btn btn-secondary" href="{{ route('admin.devices.qr', $device) }}">
                                Stiahnuť QR PNG
                            </a>
                            <a class="btn" href="{{ route('admin.devices.pdf.download', $device) }}">
                                Generovať PDF
                            </a>
                            <a class="btn btn-secondary"
                                href="{{ route('admin.devices.pdf.view', $device) }}"
                                target="_blank"
                                rel="noopener">
                                Zobraziť PDF
                            </a>
                        </div>
                    </td>
                </tr>
            @empty
                <tr>
                    <td colspan="6">Zatiaľ nie sú evidované žiadne zariadenia.</td>
                </tr>
            @endforelse
            </tbody>
        </table>

        <div class="pagination">
            {{ $devices->links() }}
        </div>
    </div>
</div>
</body>
</html>