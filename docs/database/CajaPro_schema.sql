-- =====================================================================
-- CajaPro · Caja de Ahorro y Crédito  —  Esquema MySQL 8.0 / MariaDB 10.4+
-- Motor InnoDB · utf8mb4 · montos DECIMAL(12,2) · tasas DECIMAL(5,2) (en %)
-- Pensado para recrearse luego con migraciones de Laravel.
-- =====================================================================
CREATE DATABASE IF NOT EXISTS cajapro CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE cajapro;

SET FOREIGN_KEY_CHECKS = 0;
DROP VIEW  IF EXISTS vw_balance_mensual;
DROP VIEW  IF EXISTS vw_resumen_socio_ciclo;
DROP VIEW  IF EXISTS vw_prestamos_resumen;
DROP TABLE IF EXISTS auditoria, cierre_detalle, cierres_anuales, cuotas_prestamo, prestamos,
                     aportes, fechas_corte, ciclo_meses, ciclo_socios, ciclos, socios, cajas, users;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- 1. USUARIOS DEL SISTEMA (sidebar: "Carlos Mendoza · Tesorero")
--    (Laravel añade además: password_reset_tokens, sessions,
--     personal_access_tokens/Sanctum, cache, jobs.)
-- ---------------------------------------------------------------------
CREATE TABLE users (
  id               BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name             VARCHAR(150) NOT NULL,
  email            VARCHAR(150) NOT NULL UNIQUE,
  email_verified_at TIMESTAMP NULL,
  password         VARCHAR(255) NOT NULL,
  rol              ENUM('administrador','tesorero','consulta') NOT NULL DEFAULT 'tesorero',
  cargo            VARCHAR(80) NULL,
  activo           TINYINT(1) NOT NULL DEFAULT 1,
  remember_token   VARCHAR(100) NULL,
  created_at       TIMESTAMP NULL, updated_at TIMESTAMP NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. CAJA (nombre de la caja, "Caja Comunal Progreso")
-- ---------------------------------------------------------------------
CREATE TABLE cajas (
  id         BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  nombre     VARCHAR(150) NOT NULL,
  moneda     CHAR(3) NOT NULL DEFAULT 'USD',
  created_at TIMESTAMP NULL, updated_at TIMESTAMP NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. CICLO ANUAL (menú "Ciclo 12 Meses y Cortes": parámetros generales)
--    Cada año la caja se liquida en cero; el siguiente es otro ciclo.
-- ---------------------------------------------------------------------
CREATE TABLE ciclos (
  id                        BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  caja_id                   BIGINT UNSIGNED NOT NULL,
  anio                      SMALLINT UNSIGNED NOT NULL,
  estado                    ENUM('activo','cerrado') NOT NULL DEFAULT 'activo',
  tasa_interes_mensual      DECIMAL(5,2) NOT NULL DEFAULT 2.50,   -- % base sugerido
  aporte_mensual_sugerido   DECIMAL(12,2) NOT NULL DEFAULT 100.00,
  dia_inicio_corte          TINYINT UNSIGNED NOT NULL DEFAULT 26, -- 26 = del día 26 al fin de mes sin crédito
  mes_inicio_prestamos      TINYINT UNSIGNED NOT NULL DEFAULT 2,  -- Febrero
  mes_fin_prestamos         TINYINT UNSIGNED NOT NULL DEFAULT 11, -- Noviembre
  mes_fin_ciclo             TINYINT UNSIGNED NOT NULL DEFAULT 12, -- Diciembre: tope de vencimiento de cuotas
  created_at TIMESTAMP NULL, updated_at TIMESTAMP NULL,
  UNIQUE KEY uq_ciclo_caja_anio (caja_id, anio),
  CONSTRAINT fk_ciclos_caja FOREIGN KEY (caja_id) REFERENCES cajas(id)
) ENGINE=InnoDB;

-- Calendario reglamentario (12 filas por ciclo, se generan al crear el ciclo)
CREATE TABLE ciclo_meses (
  id               BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  ciclo_id         BIGINT UNSIGNED NOT NULL,
  mes              TINYINT UNSIGNED NOT NULL,          -- 1..12
  permite_aportes  TINYINT(1) NOT NULL DEFAULT 1,
  permite_prestamos TINYINT(1) NOT NULL DEFAULT 0,     -- 0 en enero y diciembre
  plazo_max_cuotas TINYINT UNSIGNED NOT NULL DEFAULT 0,-- feb=10 ... nov=1, ene/dic=0
  UNIQUE KEY uq_mes_ciclo (ciclo_id, mes),
  CONSTRAINT fk_ciclo_meses_ciclo FOREIGN KEY (ciclo_id) REFERENCES ciclos(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Fechas de corte puntuales adicionales (sin crédito ese día)
CREATE TABLE fechas_corte (
  id        BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  ciclo_id  BIGINT UNSIGNED NOT NULL,
  fecha     DATE NOT NULL,
  motivo    VARCHAR(150) NULL,
  UNIQUE KEY uq_corte (ciclo_id, fecha),
  CONSTRAINT fk_cortes_ciclo FOREIGN KEY (ciclo_id) REFERENCES ciclos(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4. SOCIOS (menú "Registro de Socios")
-- ---------------------------------------------------------------------
CREATE TABLE socios (
  id              BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  caja_id         BIGINT UNSIGNED NOT NULL,
  codigo          VARCHAR(20)  NOT NULL,               -- SOC-001
  nombre_completo VARCHAR(150) NOT NULL,
  cedula          VARCHAR(20)  NOT NULL,
  telefono        VARCHAR(30)  NULL,
  correo          VARCHAR(150) NULL,
  activo          TINYINT(1) NOT NULL DEFAULT 1,       -- botón "Desactivar"
  created_at TIMESTAMP NULL, updated_at TIMESTAMP NULL, deleted_at TIMESTAMP NULL,
  UNIQUE KEY uq_socio_codigo (caja_id, codigo),
  UNIQUE KEY uq_socio_cedula (caja_id, cedula),
  CONSTRAINT fk_socios_caja FOREIGN KEY (caja_id) REFERENCES cajas(id)
) ENGINE=InnoDB;

-- Participación de un socio en un ciclo (aporte base propio, fecha de ingreso)
CREATE TABLE ciclo_socios (
  id               BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  ciclo_id         BIGINT UNSIGNED NOT NULL,
  socio_id         BIGINT UNSIGNED NOT NULL,
  aporte_mensual   DECIMAL(12,2) NOT NULL,             -- "Base: $100/mes"
  fecha_ingreso    DATE NOT NULL,                      -- "05 Ene 2026"
  activo           TINYINT(1) NOT NULL DEFAULT 1,
  created_at TIMESTAMP NULL, updated_at TIMESTAMP NULL,
  UNIQUE KEY uq_ciclo_socio (ciclo_id, socio_id),
  CONSTRAINT fk_cs_ciclo FOREIGN KEY (ciclo_id) REFERENCES ciclos(id),
  CONSTRAINT fk_cs_socio FOREIGN KEY (socio_id) REFERENCES socios(id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. APORTES (menú "Aportes Mensuales": matriz socio × 12 meses)
--    Revertir una celda = borrar la fila (queda registrado en auditoria).
-- ---------------------------------------------------------------------
CREATE TABLE aportes (
  id              BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  ciclo_socio_id  BIGINT UNSIGNED NOT NULL,
  mes             TINYINT UNSIGNED NOT NULL,           -- 1..12
  monto           DECIMAL(12,2) NOT NULL,
  fecha_pago      DATE NOT NULL,
  registrado_por  BIGINT UNSIGNED NULL,
  created_at TIMESTAMP NULL, updated_at TIMESTAMP NULL,
  UNIQUE KEY uq_aporte_mes (ciclo_socio_id, mes),
  KEY ix_aporte_mes (mes),
  CONSTRAINT ck_aporte_mes   CHECK (mes BETWEEN 1 AND 12),
  CONSTRAINT ck_aporte_monto CHECK (monto > 0),
  CONSTRAINT fk_aporte_cs  FOREIGN KEY (ciclo_socio_id) REFERENCES ciclo_socios(id),
  CONSTRAINT fk_aporte_usr FOREIGN KEY (registrado_por) REFERENCES users(id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. PRÉSTAMOS (menú "Otorgar y Controlar")
--    Interés simple sobre el capital: interes_total = capital × tasa% × n_cuotas
--    1.ª cuota vence el mes siguiente al otorgamiento; la última ≤ diciembre.
-- ---------------------------------------------------------------------
CREATE TABLE prestamos (
  id                 BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  codigo             VARCHAR(20) NOT NULL UNIQUE,      -- PR-2026-001
  ciclo_id           BIGINT UNSIGNED NOT NULL,
  ciclo_socio_id     BIGINT UNSIGNED NOT NULL,
  fecha_otorgamiento DATE NOT NULL,
  monto_capital      DECIMAL(12,2) NOT NULL,
  tasa_mensual       DECIMAL(5,2)  NOT NULL,           -- se guarda por préstamo (histórico)
  num_cuotas         TINYINT UNSIGNED NOT NULL,
  interes_total      DECIMAL(12,2) NOT NULL,
  total_a_pagar      DECIMAL(12,2) NOT NULL,
  valor_cuota        DECIMAL(12,2) NOT NULL,
  destino            VARCHAR(255) NULL,                -- "Destino o motivo del crédito"
  estado             ENUM('activo','pagado','anulado') NOT NULL DEFAULT 'activo',
  fecha_cancelacion  DATE NULL,
  registrado_por     BIGINT UNSIGNED NULL,
  -- Regla "un solo préstamo activo por socio": NULL si no está activo,
  -- y UNIQUE permite múltiples NULL.
  activo_unico       BIGINT UNSIGNED GENERATED ALWAYS AS (IF(estado='activo', ciclo_socio_id, NULL)) STORED,
  created_at TIMESTAMP NULL, updated_at TIMESTAMP NULL,
  UNIQUE KEY uq_un_activo_por_socio (activo_unico),
  KEY ix_prestamo_socio (ciclo_socio_id, estado),
  KEY ix_prestamo_fecha (ciclo_id, fecha_otorgamiento),
  CONSTRAINT ck_prestamo_monto  CHECK (monto_capital > 0),
  CONSTRAINT ck_prestamo_cuotas CHECK (num_cuotas BETWEEN 1 AND 10),
  CONSTRAINT fk_prest_ciclo FOREIGN KEY (ciclo_id) REFERENCES ciclos(id),
  CONSTRAINT fk_prest_cs    FOREIGN KEY (ciclo_socio_id) REFERENCES ciclo_socios(id),
  CONSTRAINT fk_prest_usr   FOREIGN KEY (registrado_por) REFERENCES users(id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 7. TABLA DE AMORTIZACIÓN + COBRO DE CUOTAS
--    Se guarda el cronograma completo al otorgar; cobrar = marcar 'pagada'.
-- ---------------------------------------------------------------------
CREATE TABLE cuotas_prestamo (
  id                BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  prestamo_id       BIGINT UNSIGNED NOT NULL,
  numero            TINYINT UNSIGNED NOT NULL,         -- 1..n
  fecha_programada  DATE NOT NULL,
  saldo_inicial     DECIMAL(12,2) NOT NULL,
  capital           DECIMAL(12,2) NOT NULL,
  interes           DECIMAL(12,2) NOT NULL,
  valor_cuota       DECIMAL(12,2) NOT NULL,
  saldo_restante    DECIMAL(12,2) NOT NULL,
  estado            ENUM('pendiente','pagada') NOT NULL DEFAULT 'pendiente',
  fecha_pago        DATE NULL,
  cobrado_por       BIGINT UNSIGNED NULL,
  created_at TIMESTAMP NULL, updated_at TIMESTAMP NULL,
  UNIQUE KEY uq_cuota (prestamo_id, numero),
  KEY ix_cuota_estado (estado, fecha_programada),
  KEY ix_cuota_pago (fecha_pago),
  CONSTRAINT fk_cuota_prest FOREIGN KEY (prestamo_id) REFERENCES prestamos(id) ON DELETE CASCADE,
  CONSTRAINT fk_cuota_usr   FOREIGN KEY (cobrado_por) REFERENCES users(id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 8. CIERRE ANUAL Y REPARTO (menú "Cierre y Reparto Anual")
--    Foto fija del reparto; los datos vivos se calculan con las vistas.
-- ---------------------------------------------------------------------
CREATE TABLE cierres_anuales (
  id                 BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  ciclo_id           BIGINT UNSIGNED NOT NULL UNIQUE,
  fecha_cierre       DATE NOT NULL,
  num_socios         SMALLINT UNSIGNED NOT NULL,
  total_aportes      DECIMAL(12,2) NOT NULL,
  total_intereses    DECIMAL(12,2) NOT NULL,
  ganancia_por_socio DECIMAL(12,2) NOT NULL,           -- intereses ÷ socios
  total_repartido    DECIMAL(12,2) NOT NULL,
  saldo_final        DECIMAL(12,2) NOT NULL DEFAULT 0.00, -- debe quedar en 0
  observaciones      VARCHAR(255) NULL,
  ejecutado_por      BIGINT UNSIGNED NULL,
  created_at TIMESTAMP NULL, updated_at TIMESTAMP NULL,
  CONSTRAINT fk_cierre_ciclo FOREIGN KEY (ciclo_id) REFERENCES ciclos(id),
  CONSTRAINT fk_cierre_usr   FOREIGN KEY (ejecutado_por) REFERENCES users(id)
) ENGINE=InnoDB;

CREATE TABLE cierre_detalle (
  id              BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  cierre_id       BIGINT UNSIGNED NOT NULL,
  ciclo_socio_id  BIGINT UNSIGNED NOT NULL,
  aportes         DECIMAL(12,2) NOT NULL,
  ganancia        DECIMAL(12,2) NOT NULL,
  total_a_recibir DECIMAL(12,2) NOT NULL,
  entregado       TINYINT(1) NOT NULL DEFAULT 0,
  fecha_entrega   DATE NULL,
  UNIQUE KEY uq_cierre_socio (cierre_id, ciclo_socio_id),
  CONSTRAINT fk_cd_cierre FOREIGN KEY (cierre_id) REFERENCES cierres_anuales(id) ON DELETE CASCADE,
  CONSTRAINT fk_cd_cs     FOREIGN KEY (ciclo_socio_id) REFERENCES ciclo_socios(id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 9. AUDITORÍA (quién registró / revirtió / anuló qué)
-- ---------------------------------------------------------------------
CREATE TABLE auditoria (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id        BIGINT UNSIGNED NULL,
  accion         VARCHAR(40) NOT NULL,                 -- crear, revertir, cobrar, cerrar_ciclo...
  entidad        VARCHAR(60) NOT NULL,                 -- aportes, prestamos, cuotas_prestamo...
  entidad_id     BIGINT UNSIGNED NULL,
  datos_antes    JSON NULL,
  datos_despues  JSON NULL,
  ip             VARCHAR(45) NULL,
  created_at     TIMESTAMP NULL,
  KEY ix_aud_entidad (entidad, entidad_id),
  CONSTRAINT fk_aud_usr FOREIGN KEY (user_id) REFERENCES users(id)
) ENGINE=InnoDB;

-- =====================================================================
-- VISTAS DE REPORTE (valores derivados: NO se almacenan en tablas)
-- =====================================================================

-- Panel principal / Balance Mensual y Anual: una fila por ciclo y mes
CREATE VIEW vw_balance_mensual AS
SELECT
  m.ciclo_id, m.mes,
  COALESCE(a.aportes,0)              AS aportes,
  COALESCE(c.capital_recuperado,0)   AS capital_recuperado,
  COALESCE(c.intereses,0)            AS intereses,
  COALESCE(a.aportes,0)+COALESCE(c.capital_recuperado,0)+COALESCE(c.intereses,0) AS total_ingresos,
  COALESCE(p.prestamos,0)            AS prestamos_otorgados,
  COALESCE(a.aportes,0)+COALESCE(c.capital_recuperado,0)+COALESCE(c.intereses,0)-COALESCE(p.prestamos,0) AS flujo_neto
FROM ciclo_meses m
LEFT JOIN (SELECT cs.ciclo_id, ap.mes, SUM(ap.monto) aportes
           FROM aportes ap JOIN ciclo_socios cs ON cs.id=ap.ciclo_socio_id
           GROUP BY cs.ciclo_id, ap.mes) a ON a.ciclo_id=m.ciclo_id AND a.mes=m.mes
LEFT JOIN (SELECT pr.ciclo_id, MONTH(q.fecha_pago) mes, SUM(q.capital) capital_recuperado, SUM(q.interes) intereses
           FROM cuotas_prestamo q JOIN prestamos pr ON pr.id=q.prestamo_id
           WHERE q.estado='pagada' AND pr.estado<>'anulado'
           GROUP BY pr.ciclo_id, MONTH(q.fecha_pago)) c ON c.ciclo_id=m.ciclo_id AND c.mes=m.mes
LEFT JOIN (SELECT ciclo_id, MONTH(fecha_otorgamiento) mes, SUM(monto_capital) prestamos
           FROM prestamos WHERE estado<>'anulado'
           GROUP BY ciclo_id, MONTH(fecha_otorgamiento)) p ON p.ciclo_id=m.ciclo_id AND p.mes=m.mes;

-- Reporte por socio: aportes, deuda, pagos de préstamos, liquidación proyectada
-- (la ganancia igualitaria = intereses totales del ciclo ÷ socios activos; la calcula la app o el JOIN)
CREATE VIEW vw_resumen_socio_ciclo AS
SELECT
  cs.id AS ciclo_socio_id, cs.ciclo_id, s.id AS socio_id, s.codigo, s.nombre_completo,
  COALESCE(ap.total_aportes,0)   AS total_aportes,
  COALESCE(ap.meses_aportados,0) AS meses_aportados,
  COALESCE(pg.capital_pagado,0)  AS capital_pagado,
  COALESCE(pg.interes_pagado,0)  AS interes_pagado,
  COALESCE(dd.capital_pendiente,0) AS saldo_prestamo_actual,
  CASE WHEN EXISTS (SELECT 1 FROM prestamos x WHERE x.ciclo_socio_id=cs.id AND x.estado='activo')
       THEN 'bloqueado' ELSE 'habilitado' END AS estado_credito
FROM ciclo_socios cs
JOIN socios s ON s.id=cs.socio_id
LEFT JOIN (SELECT ciclo_socio_id, SUM(monto) total_aportes, COUNT(*) meses_aportados
           FROM aportes GROUP BY ciclo_socio_id) ap ON ap.ciclo_socio_id=cs.id
LEFT JOIN (SELECT pr.ciclo_socio_id, SUM(q.capital) capital_pagado, SUM(q.interes) interes_pagado
           FROM cuotas_prestamo q JOIN prestamos pr ON pr.id=q.prestamo_id
           WHERE q.estado='pagada' AND pr.estado<>'anulado' GROUP BY pr.ciclo_socio_id) pg ON pg.ciclo_socio_id=cs.id
LEFT JOIN (SELECT pr.ciclo_socio_id, SUM(q.capital) capital_pendiente
           FROM cuotas_prestamo q JOIN prestamos pr ON pr.id=q.prestamo_id
           WHERE q.estado='pendiente' AND pr.estado='activo' GROUP BY pr.ciclo_socio_id) dd ON dd.ciclo_socio_id=cs.id;

-- Préstamos: progreso de cuotas (3 / 9), capital pendiente, por cobrar.
-- OJO: el KPI "Por cobrar" del panel de la app = SUM(capital_pendiente) (ej. $900),
--      no la suma de cuotas con interés (por_cobrar, ej. $1.081,50).
CREATE VIEW vw_prestamos_resumen AS
SELECT
  p.id AS prestamo_id, p.codigo, p.ciclo_id, p.ciclo_socio_id, p.fecha_otorgamiento,
  p.monto_capital, p.interes_total, p.total_a_pagar, p.num_cuotas, p.estado,
  SUM(q.estado='pagada')                                   AS cuotas_pagadas,
  SUM(CASE WHEN q.estado='pendiente' THEN q.capital  END)  AS capital_pendiente,
  SUM(CASE WHEN q.estado='pendiente' THEN q.valor_cuota END) AS por_cobrar
FROM prestamos p
JOIN cuotas_prestamo q ON q.prestamo_id=p.id
GROUP BY p.id, p.codigo, p.ciclo_id, p.ciclo_socio_id, p.fecha_otorgamiento,
         p.monto_capital, p.interes_total, p.total_a_pagar, p.num_cuotas, p.estado;

-- ---------------------------------------------------------------------
-- Fórmulas de los KPIs del panel (se calculan en consulta, no se guardan):
--   Saldo Total (Patrimonio) = Σ aportes + Σ intereses cobrados
--   Saldo Líquido en Caja    = Σ aportes + Σ capital recuperado + Σ intereses − Σ préstamos otorgados
--   División por socio       = Saldo Total ÷ socios activos del ciclo
--   Ganancia por socio       = Σ intereses cobrados ÷ socios activos del ciclo
-- ---------------------------------------------------------------------
