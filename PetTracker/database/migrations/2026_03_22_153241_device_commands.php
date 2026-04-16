<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('device_commands', function (Blueprint $table) {
            $table->id();

            $table->uuid('request_id')->unique();
            $table->unsignedBigInteger('device_id');

            $table->string('command', 100);
            $table->json('data')->nullable();

            $table->string('status', 32)->default('queued'); // queued|published|acknowledged|failed|timeout
            $table->string('result', 32)->nullable();        // ok|error|...
            $table->text('error_message')->nullable();

            $table->timestamp('issued_at')->nullable();
            $table->timestamp('published_at')->nullable();
            $table->timestamp('acknowledged_at')->nullable();

            $table->json('mqtt_payload')->nullable();
            $table->json('ack_payload')->nullable();

            $table->unsignedBigInteger('requested_by_user_id')->nullable();

            $table->timestamps();

            $table->index(['device_id', 'status']);
            $table->index(['device_id', 'command']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('device_commands');
    }
};