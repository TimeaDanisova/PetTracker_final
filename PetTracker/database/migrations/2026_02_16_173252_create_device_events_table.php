<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('device_events', function (Blueprint $table) {
            $table->id();
            $table->foreignId('device_id')->constrained()->cascadeOnDelete();

            $table->string('type', 50); // geofence_exit, geofence_enter, ...
            $table->string('message')->nullable();
            $table->decimal('latitude', 10, 7)->nullable();
            $table->decimal('longitude', 10, 7)->nullable();
            $table->json('data')->nullable();

            $table->timestamps();

            $table->index(['device_id', 'created_at']);
            $table->index(['device_id', 'type', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('device_events');
    }
};
