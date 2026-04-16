<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        Schema::create('locations', function (Blueprint $table) {
            $table->id();

            $table->foreignId('device_id')->constrained()->cascadeOnDelete();

            $table->decimal('latitude', 10, 7);
            $table->decimal('longitude', 10, 7);

            $table->decimal('speed_kmph', 8, 2)->nullable();
            $table->decimal('altitude_m', 8, 2)->nullable();
            $table->decimal('accuracy_m', 8, 2)->nullable();

            $table->unsignedSmallInteger('visible_satellites')->nullable();
            $table->unsignedSmallInteger('used_satellites')->nullable();

            $table->timestamp('fix_time')->nullable();

            $table->json('raw_payload')->nullable();

            $table->timestamps();

            $table->index(['device_id', 'created_at']);
            $table->index(['device_id', 'fix_time']);
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::dropIfExists('locations');
    }
};
