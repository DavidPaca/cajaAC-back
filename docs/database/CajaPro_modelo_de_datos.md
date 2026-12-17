# CajaPro · Modelo de datos (MySQL + Laravel)

Basado en el recorrido de los 11 menús de la app de AI Studio. El esquema ejecutable está en `CajaPro_schema.sql`.

## 1. Menú de la app → tablas

| Módulo / menú | Tablas que lo respaldan |
|---|---|
| Sidebar (usuario "Tesorero") | `users` |
| 1 · Panel Principal | `vw_balance_mensual`, `vw_prestamos_resumen`, `vw_resumen_socio_ciclo` |
| 1 · Ciclo 12 Meses y Cortes | `cajas`, `ciclos`, `ciclo_meses`, `fechas_corte` |
| 2 · Registro de Socios | `socios`, `ciclo_socios` |
| 2 · Aportes Mensuales (matriz 12 meses) | `aportes` |
| 2 · Reporte por Socio | `vw_resumen_socio_ciclo`, `aportes`, `prestamos`, `cuotas_prestamo` |
| 3 · Otorgar Préstamo | `prestamos`, `cuotas_prestamo` (se genera el cronograma) |
| 3 · Cobro de Cuotas | `cuotas_prestamo` (estado `pagada`, `fecha_pago`) |
| 3 · Tablas de Amortización | `cuotas_prestamo` |
| 4 · Balance Mensual y Anual | `vw_balance_mensual` |
| 4 · Cierre y Reparto Anual | `cierres_anuales`, `cierre_detalle` |

## 2. Decisiones de diseño

- **Ciclo anual como eje.** Cada año la caja queda en cero, así que todo cuelga de `ciclos`. El año siguiente es otro ciclo con sus propios socios, aportes y préstamos.
- **`socios` vs `ciclo_socios`.** `socios` guarda los datos personales una sola vez. `ciclo_socios` guarda la participación en un año (aporte base, fecha de ingreso). Aportes, préstamos y reparto apuntan a `ciclo_socios`.
- **Cronograma guardado.** Al otorgar un préstamo se insertan todas sus filas en `cuotas_prestamo`. Cobrar una cuota es marcarla `pagada`. Así un cambio posterior de la tasa no altera préstamos viejos, y la tasa se guarda en cada `prestamos`.
- **Un préstamo activo por socio, a nivel de BD.** La columna generada `prestamos.activo_unico` vale `ciclo_socio_id` solo si el estado es `activo`, y tiene índice único. MySQL permite varios NULL, así que los préstamos pagados no estorban.
- **Valores derivados no se guardan.** Saldo líquido, patrimonio, división por socio, "progreso 3/9" y capital pendiente salen de las vistas. Solo el cierre anual guarda una foto fija del reparto.
- **Revertir un aporte** (clic en la celda de la matriz) borra la fila de `aportes` y deja el registro en `auditoria`.
- **Montos** `DECIMAL(12,2)`. **Tasas** `DECIMAL(5,2)` en porcentaje (2.50 = 2,5 %).

## 3. Reglas de negocio observadas (van en el backend)

| Regla | Detalle comprobado en la app |
|---|---|
| Interés | Simple sobre el capital original: `interés_total = capital × tasa% × n_cuotas`. Ej.: 400 × 2,5 % × 6 = 60,00. |
| Cuota | `capital ÷ n` de capital + `capital × tasa%` de interés cada mes. La última cuota absorbe el redondeo (66,65 en lugar de 66,67). |
| Fechas | La cuota 1 vence el mes siguiente al otorgamiento, el mismo día del mes. La última no pasa de diciembre. |
| Plazo máximo | `12 − mes de otorgamiento` cuotas: febrero 10, marzo 9, …, noviembre 1. |
| Ventana de crédito | Solo febrero–noviembre. Enero y diciembre solo recaudan. |
| Corte | Sin crédito del día 26 al fin de mes (configurable, `ciclos.dia_inicio_corte`). Además `fechas_corte` para días puntuales. |
| Un solo préstamo | Bloqueado hasta pagar todas las cuotas. Al pagar la última: `estado='pagado'`, `fecha_cancelacion`, y el socio queda habilitado. |
| Cierre | Solo si no hay préstamos activos. Reparto: cada socio recibe sus aportes + (intereses totales ÷ socios). La caja queda en 0. |
| Saldo líquido | Aportes + capital recuperado + intereses − préstamos otorgados. |
| Saldo total (patrimonio) | Aportes + intereses cobrados. |
| Por cobrar (KPI del panel) | Es el **capital pendiente** (900), no el total con intereses (1.081,50). |
| "Proyectado anual" de intereses | `SUM(prestamos.interes_total)` del ciclo (270,25 en el demo). |

Con los datos demo de la app, estas fórmulas reproducen: aportes 3.500, capital recuperado 610, intereses 88,75, préstamos 1.510, saldo líquido 2.688,75, patrimonio 3.588,75, 598,13 por socio y 14,79 de ganancia por socio.

## 4. Orden de migraciones Laravel

1. `users` (la de Laravel, con `rol` y `cargo`), más `sessions`, `password_reset_tokens` y `personal_access_tokens` si usarás Sanctum
2. `cajas`
3. `ciclos`
4. `ciclo_meses`, `fechas_corte`
5. `socios`
6. `ciclo_socios`
7. `aportes`
8. `prestamos` (la columna generada: `$table->unsignedBigInteger('activo_unico')->storedAs("IF(estado='activo', ciclo_socio_id, NULL)")->nullable()->unique();`)
9. `cuotas_prestamo`
10. `cierres_anuales`, `cierre_detalle`
11. `auditoria`
12. Las tres vistas, con `DB::statement('CREATE VIEW ...')` en una migración propia

## 5. Pendiente de definir contigo

- **Regla de corte.** La app bloquea del día 26 al fin de mes, pero Gemini preguntó si debe ser solo el último día. Ese parámetro ya es configurable.
- **Multi-caja.** El esquema admite varias cajas (`cajas`). Si será una sola, se puede simplificar.
- **Validación de fondos.** No comprobé si la app impide prestar más que el saldo líquido. Conviene decidirlo en el backend.
- **Roles.** Solo vi un usuario (Tesorero). El campo `rol` deja espacio para administrador y consulta.
