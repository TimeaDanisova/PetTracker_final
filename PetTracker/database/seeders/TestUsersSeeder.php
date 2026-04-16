<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

class TestUsersSeeder extends Seeder
{
    public function run(): void
    {
        DB::table('users')->upsert(
            [
                [
                    'id' => 1,
                    'name' => 'admin',
                    'email' => 'admin@mail.sk',
                    'email_verified_at' => null,
                    'password' => '$2y$12$EJttYYm5UC/2hG1XvZ2/U.xrPMqY0Fe6fV0SuCVSZzZQWjfMvG2zG',
                    'remember_token' => null,
                    'created_at' => '2026-03-22 19:19:19',
                    'updated_at' => '2026-03-22 19:19:19',
                    'is_admin' => true,
                ],
                [
                    'id' => 2,
                    'name' => 'user',
                    'email' => 'user@mail.sk',
                    'email_verified_at' => null,
                    'password' => '$2y$12$Gy4DsA7Ig9uZmSfyIEFqVO5BRdzfg5mJG6dV4vtsknFwB/AK1EZ3y',
                    'remember_token' => null,
                    'created_at' => '2026-03-22 19:19:19',
                    'updated_at' => '2026-03-22 19:19:19',
                    'is_admin' => false,
                ],
            ],
            ['id'],
            [
                'name',
                'email',
                'email_verified_at',
                'password',
                'remember_token',
                'created_at',
                'updated_at',
                'is_admin',
            ]
        );

        // fix PostgreSQL sequence after manual IDs
        DB::statement("
            SELECT setval(
                pg_get_serial_sequence('users', 'id'),
                COALESCE((SELECT MAX(id) FROM users), 1)
            );
        ");
    }
}