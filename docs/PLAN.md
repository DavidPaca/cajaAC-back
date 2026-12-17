# CajaAC · Plan de desarrollo del backend

Caja de Ahorro y Crédito de 12 meses calendario. Referencia funcional: prototipo "CajaPro" en Google AI Studio (11 menús revisados).
Base técnica: Laravel 10.50 + Sanctum 3.3 + MySQL (phpMyAdmin), mismas versiones y convenciones que `ligaDN-back`.

Documentos de apoyo (en `docs/database/`): `CajaPro_modelo_de_datos.md` (reglas y decisiones), `CajaPro_schema.sql` (esquema de referencia), `ER.md` (diagrama).

## Fase 0 · Preparación y decisiones (antes de escribir migraciones)

| # | Decisión | Propuesta | Estado |
|---|---|---|---|
| 0.1 | Nombre de PK | ligaDN usa `<entidad>_id` (`category_id`). El esquema propuesto usa `id`. Recomendado: **seguir ligaDN** (`socio_id`, `prestamo_id`…) para que el front reutilice el estilo | Por confirmar |
| 0.2 | Estado de registros | ligaDN usa `status` CHAR `V` (vigente). El esquema usa `activo` booleano y enums propios (`estado`). Recomendado: mantener enums donde hay ciclo de vida (préstamo, cuota) y `status V/E` solo en catálogos | Por confirmar |
| 0.3 | Regla de corte | Hoy: sin crédito del día 26 al fin de mes. Gemini preguntó si debe ser solo el último día. Es parámetro (`ciclos.dia_inicio_corte`) | **Pendiente del usuario** |
| 0.4 | Una sola caja o varias | El esquema admite varias (`cajas`) | Por confirmar |
| 0.5 | ¿Se valida que el préstamo no supere el saldo líquido? | Recomendado: sí | Por confirmar |
| 0.6 | Roles y permisos | `administrador`, `tesorero`, `consulta` en `users.rol` | Por confirmar |
| 0.7 | Fecha operativa | El prototipo la simula. En producción usar la fecha real (`now()`); en pruebas, `Carbon::setTestNow()` | Propuesto |

Entrega: decisiones registradas en este archivo.

## Fase 1 · Base de datos (migraciones, vistas y datos demo)

1. Migraciones, en este orden: `cajas` → `ciclos` → `ciclo_meses` y `fechas_corte` → `socios` → `ciclo_socios` → `aportes` → `prestamos` (columna generada `activo_unico`) → `cuotas_prestamo` → `cierres_anuales` y `cierre_detalle` → `auditoria`. `users`, `personal_access_tokens`, `failed_jobs` y `password_reset_tokens` ya están creadas.
2. Migraciones de vistas con `DB::statement`, como `view_goleadores` en ligaDN: `view_balance_mensual`, `view_resumen_socio_ciclo`, `view_prestamos_resumen`.
3. Modelos Eloquent con `$table`, `$primaryKey` y `$fillable`, más relaciones (`Ciclo hasMany CicloSocio`, `Prestamo hasMany CuotaPrestamo`, etc.).
4. `DatabaseSeeder`: caja, ciclo 2026 con sus 12 meses, 6 socios, aportes de enero a junio y los 3 préstamos del demo (PR-2026-001 pagado, 002 y 003 activos).

**Criterio de aceptación:** con el seeder, las vistas devuelven exactamente los números del prototipo: aportes $3.500, capital recuperado $610, intereses $88,75, préstamos $1.510, saldo líquido $2.688,75, patrimonio $3.588,75, $598,13 por socio, $14,79 de ganancia por socio y capital por cobrar $900.

Pruebas: `php artisan migrate:fresh --seed` sin errores. Se verifica en phpMyAdmin que se rechaza un segundo préstamo activo para el mismo socio.

## Fase 2 · API (convención ligaDN: GET listar, POST `-create`, `-update/{id}`, `-delete/{id}`)

Servicios de negocio en `app/Services/` (los controladores quedan delgados):

| Servicio | Responsabilidad |
|---|---|
| `AmortizacionService` | Calcula cronograma: interés simple `capital × tasa × n`, cuota de capital `capital ÷ n`, última cuota absorbe redondeo, 1.ª cuota al mes siguiente (mismo día, ajustado a fin de mes) |
| `ReglasCreditoService` | Valida: mes de febrero a noviembre, fuera de corte, un solo préstamo activo, cuotas ≤ `12 − mes`, monto ≤ saldo líquido |
| `BalanceService` | Saldo líquido, patrimonio, división por socio y proyección anual de intereses |
| `CierreService` | Cierra el ciclo: exige 0 préstamos activos, calcula el reparto, guarda el snapshot, pone el ciclo en `cerrado` |

**Auth** (hecho): `POST /login`, `POST /logout`, `GET /user`.

| Módulo (menú) | Endpoints |
|---|---|
| 1 · Ciclo y cortes | `GET /ciclo`, `GET /ciclo-active`, `POST /ciclo-create`, `POST /ciclo-update/{ciclo_id}`, `GET /ciclo-calendario/{ciclo_id}`, `POST /fecha-corte-create`, `POST /fecha-corte-delete/{id}`, `GET /ciclo-validar-fecha?fecha=` |
| 1 · Panel principal | `GET /panel/{ciclo_id}` (KPIs, flujo mensual, préstamos activos, estado crediticio por socio) |
| 2 · Socios | `GET /socio`, `POST /socio-create`, `POST /socio-update/{socio_id}`, `POST /socio-delete/{socio_id}` (desactiva) |
| 2 · Aportes | `GET /aporte-matriz/{ciclo_id}`, `POST /aporte-create`, `POST /aporte-delete/{aporte_id}` (revertir) |
| 2 · Reporte por socio | `GET /reporte-socio/{ciclo_socio_id}` (+ `?formato=csv`) |
| 3 · Préstamos | `GET /prestamo`, `GET /prestamo-simular`, `POST /prestamo-create`, `GET /prestamo-unique/{prestamo_id}` |
| 3 · Cobro de cuotas | `GET /cuota-pendientes`, `POST /cuota-cobrar/{cuota_id}` |
| 3 · Amortización | `GET /prestamo-amortizacion/{prestamo_id}` (+ `?formato=csv`) |
| 4 · Balance mensual/anual | `GET /reporte-balance/{ciclo_id}` (+ `?formato=csv`) |
| 4 · Cierre y reparto | `GET /cierre-preview/{ciclo_id}`, `POST /cierre-ejecutar/{ciclo_id}` |

Transversal: toda escritura corre en `DB::transaction` y deja registro en `auditoria`. Los errores usan el formato JSON de ligaDN (`mensaje`, `error`, `detalles`). Los reportes imprimibles se resuelven en el front o con dompdf, a decidir.

**Criterio de aceptación:** cada pantalla del prototipo se arma con una o dos llamadas, y las cifras coinciden con el demo.

## Fase 3 · Pruebas automáticas (PHPUnit, `tests/Feature`)

- Amortización: 400 a 6 cuotas = interés 60,00 y última cuota 76,65. 720 a 9 cuotas = 98,00 por cuota. 490 a 7 cuotas = 82,25.
- Plazo máximo por mes: febrero 10, junio 6, noviembre 1.
- Rechazos: crédito en enero, diciembre y días de corte; segundo préstamo activo; cuotas por encima del máximo.
- Pagar la última cuota pasa el préstamo a `pagado` y habilita al socio.
- Aporte duplicado en el mismo mes rechazado; reversión de aporte con auditoría.
- Cierre: rechazado con préstamos activos; con todo pagado, el saldo final queda en 0,00.
- Autenticación: rutas protegidas sin token → 401; usuario inactivo → 403.

## Fase 4 · Integración con el front

Contrato de API acordado, CORS ajustado (hoy `*`, restringir al dominio del front), manejo de errores uniforme y colección de Postman. Datos demo cargados por seeder para validar pantalla por pantalla contra el prototipo.

## Fase 5 · Cierre del proyecto

Revisión de seguridad (roles por ruta, `APP_DEBUG=false`, token con expiración), respaldo de la base de datos y manual breve de puesta en marcha.

## Orden sugerido

Fase 0 → Fase 1 → Fase 2 módulo por módulo (1, 2, 3, 4) con sus pruebas de la Fase 3 → Fase 4 → Fase 5.
