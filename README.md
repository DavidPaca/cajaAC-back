# cajaAC-back

Backend API de **CajaAC**, caja de ahorro y crédito de 12 meses calendario.
Laravel 10.50 · Sanctum 3.3 · PHP 8.1+ · MySQL. Mismas versiones y convenciones que `ligaDN-back`.

## Puesta en marcha (Windows + XAMPP/phpMyAdmin)

```bash
composer install
cp .env.example .env          # en Windows: copy .env.example .env
php artisan key:generate
# Crear la base "cajaac" en http://localhost/phpmyadmin (utf8mb4_unicode_ci)
php artisan migrate --seed
php artisan serve              # http://localhost:8000/api
```

Usuario inicial (seeder): `admin@cajaac.test` / `123456789`. Cámbialo antes de producción.

Prueba rápida:

```bash
curl -X POST http://localhost:8000/api/login -H "Accept: application/json" \
  -d "email=admin@cajaac.test" -d "password=123456789"
```

## Estructura

```
app/Http/Controllers/   Controladores planos (convención ligaDN)
app/Models/             Modelos Eloquent
app/Services/           Reglas de negocio (amortización, crédito, balance, cierre)
database/migrations/    Tablas y vistas (Fase 1)
routes/api.php          GET /x, POST /x-create, /x-update/{id}, /x-delete/{id}
docs/PLAN.md            Plan de desarrollo por fases
docs/database/          Modelo de datos, esquema SQL de referencia y diagrama ER
```

## Estado

- Esqueleto Laravel creado, con login/logout por Sanctum y tabla `users` (rol, cargo, activo).
- Pendiente: Fase 0 (decisiones) y Fase 1 (migraciones del dominio). Ver `docs/PLAN.md`.
# cajaAC-back
