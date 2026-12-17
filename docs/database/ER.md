# Diagrama entidad-relación (Mermaid)

Se visualiza en GitHub, VS Code (extensión Mermaid) o en https://mermaid.live

```mermaid
erDiagram
  cajas ||--o{ ciclos : tiene
  cajas ||--o{ socios : agrupa
  ciclos ||--|{ ciclo_meses : calendario
  ciclos ||--o{ fechas_corte : cortes
  ciclos ||--o{ ciclo_socios : participan
  socios ||--o{ ciclo_socios : se_inscribe
  ciclo_socios ||--o{ aportes : paga
  ciclo_socios ||--o{ prestamos : solicita
  ciclos ||--o{ prestamos : otorga
  prestamos ||--|{ cuotas_prestamo : amortiza
  ciclos ||--o| cierres_anuales : cierra
  cierres_anuales ||--|{ cierre_detalle : reparte
  ciclo_socios ||--o{ cierre_detalle : recibe
  users ||--o{ auditoria : registra
  cajas {
    bigint id PK
    string nombre
  }
  ciclos {
    bigint id PK
    bigint caja_id FK
    int anio
    enum estado
    decimal tasa_interes_mensual
    decimal aporte_mensual_sugerido
    int dia_inicio_corte
  }
  ciclo_meses {
    bigint id PK
    bigint ciclo_id FK
    int mes
    bool permite_prestamos
    int plazo_max_cuotas
  }
  fechas_corte {
    bigint id PK
    bigint ciclo_id FK
    date fecha
  }
  socios {
    bigint id PK
    bigint caja_id FK
    string codigo
    string nombre_completo
    string cedula
    string telefono
    string correo
    bool activo
  }
  ciclo_socios {
    bigint id PK
    bigint ciclo_id FK
    bigint socio_id FK
    decimal aporte_mensual
    date fecha_ingreso
  }
  aportes {
    bigint id PK
    bigint ciclo_socio_id FK
    int mes
    decimal monto
    date fecha_pago
  }
  prestamos {
    bigint id PK
    string codigo
    bigint ciclo_id FK
    bigint ciclo_socio_id FK
    date fecha_otorgamiento
    decimal monto_capital
    decimal tasa_mensual
    int num_cuotas
    decimal interes_total
    enum estado
  }
  cuotas_prestamo {
    bigint id PK
    bigint prestamo_id FK
    int numero
    date fecha_programada
    decimal capital
    decimal interes
    decimal saldo_restante
    enum estado
    date fecha_pago
  }
  cierres_anuales {
    bigint id PK
    bigint ciclo_id FK
    date fecha_cierre
    decimal total_aportes
    decimal total_intereses
    decimal ganancia_por_socio
  }
  cierre_detalle {
    bigint id PK
    bigint cierre_id FK
    bigint ciclo_socio_id FK
    decimal aportes
    decimal ganancia
    decimal total_a_recibir
  }
  users {
    bigint id PK
    string name
    string email
    enum rol
  }
  auditoria {
    bigint id PK
    bigint user_id FK
    string accion
    string entidad
    json datos_antes
    json datos_despues
  }
```
