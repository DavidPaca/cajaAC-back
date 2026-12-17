<?php

use App\Http\Controllers\AuthController;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| API Routes - CajaAC (Caja de Ahorro y Crédito)
|--------------------------------------------------------------------------
| Misma convención que ligaDN-back:
|   GET  /x                -> listar
|   POST /x-create         -> crear
|   POST /x-update/{x_id}  -> actualizar
|   POST /x-delete/{x_id}  -> eliminar / desactivar
| Los módulos se irán agregando en la Fase 2 (ver docs/PLAN.md).
*/

/////////// --- 1. RUTAS PÚBLICAS (Sin token) ---
Route::post('/login', [AuthController::class, 'login']);

/////////// --- 2. RUTAS PROTEGIDAS (Requieren Token Sanctum) ---
Route::middleware('auth:sanctum')->group(function () {

    /////////////////////////////////////////////////// USUARIO ///////////////////////////////////////////////////
    Route::get('/user', function (Request $request) {
        return $request->user();
    });

    /////////////////////////////////////////////////// LOGOUT ///////////////////////////////////////////////////
    Route::post('/logout', [AuthController::class, 'logout']);

    // FASE 2 · Módulo 1 · Ciclo y cortes ........ /ciclo, /ciclo-create, /ciclo-calendario/{ciclo_id}, /ciclo-validar-fecha
    // FASE 2 · Módulo 2 · Socios y aportes ...... /socio*, /aporte-matriz/{ciclo_id}, /aporte-create, /aporte-delete/{aporte_id}
    // FASE 2 · Módulo 3 · Préstamos y cartera ... /prestamo*, /prestamo-amortizacion/{prestamo_id}, /cuota-cobrar/{cuota_id}
    // FASE 2 · Módulo 4 · Reportes y cierre ..... /panel/{ciclo_id}, /reporte-socio/*, /reporte-balance/*, /cierre-*
});
