<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;

class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        /////////// USUARIOS ///////////
        $user = new \App\Models\User;
        $user->name = "Carlos Mendoza";
        $user->email = "admin@cajaac.test";
        $user->password = bcrypt('123456789'); // CAMBIAR en producción
        $user->rol = "administrador";
        $user->cargo = "Tesorero";
        $user->activo = true;
        $user->save();

        // Fase 1 agregará aquí: caja, ciclo 2026, socios, aportes y préstamos demo.
    }
}
