<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('device_settings', function (Blueprint $table) {
            $table->id();
            $table->foreignId('device_id')->constrained()->cascadeOnDelete();

            // example settings fields
            $table->integer('telemetry_interval_seconds')->default(60);
            $table->integer('gps_poll_interval_seconds')->default(20);
            $table->boolean('alerts_enabled')->default(true);
            $table->boolean('geofence_enabled')->default(true);

            $table->timestamps();

            $table->unique('device_id');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('device_settings');
    }
};