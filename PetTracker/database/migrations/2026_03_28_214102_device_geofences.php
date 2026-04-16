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
        DB::statement('CREATE EXTENSION IF NOT EXISTS postgis');

        Schema::create('device_geofences', function (Blueprint $table) {
            $table->id();
            $table->foreignId('device_id')->constrained()->cascadeOnDelete();
            $table->string('name');
            $table->text('description')->nullable();
            $table->boolean('is_active')->default(false);
            $table->timestamps();
        });

        DB::statement(
            'ALTER TABLE device_geofences
             ADD COLUMN polygon geometry(Polygon, 4326) NOT NULL'
        );

        DB::statement(
            'CREATE INDEX device_geofences_polygon_gix
             ON device_geofences
             USING GIST (polygon)'
        );

        DB::statement(
            'CREATE UNIQUE INDEX device_geofences_one_active_per_device
             ON device_geofences (device_id)
             WHERE is_active = true'
        );
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        DB::statement('DROP INDEX IF EXISTS device_geofences_one_active_per_device');
        DB::statement('DROP INDEX IF EXISTS device_geofences_polygon_gix');
        Schema::dropIfExists('device_geofences');
    }
};
