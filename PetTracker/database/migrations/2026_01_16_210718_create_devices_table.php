<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('devices', function (Blueprint $table) {
            $table->id();

            $table->foreignId('user_id')->nullable()->constrained()->nullOnDelete();

            $table->string('name')->nullable();
            $table->string('qr_code')->nullable();
            $table->string('device_key_hash')->nullable();

            $table->boolean('is_active')->default(false);

            $table->timestamp('activated_at')->nullable();
            $table->timestamp('geofence_last_checked_at')->nullable();           
            $table->timestamp('last_seen_at')->nullable();

            $table->decimal('last_latitude', 10, 7)->nullable();
            $table->decimal('last_longitude', 10, 7)->nullable();
            $table->timestamp('last_location_at')->nullable();
            $table->integer('battery_percentage')->nullable();

            $table->timestamps();

            $table->index('last_location_at');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('devices');
    }
};