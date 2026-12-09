/* =====================================================================
   villagym_db - FINANZAS: libro de caja (migración, no borra datos)
   Ejecutar después de 04_mensualidades.sql. Se puede ejecutar varias veces.

   - personal.sueldo_mensual: sueldo acordado de cada empleado.
   - movimientos: TODO lo que entra y sale de caja.
       ingresos: mensualidad (ligada a su inscripción), venta, otro_ingreso
       egresos : sueldo (ligado al empleado y al mes), alquiler, servicios,
                 mantenimiento, compras, otro_gasto
   - Reglas en la base:
       * monto > 0 y categoría coherente con el tipo
       * un sueldo siempre tiene empleado y mes; nunca se paga dos veces el mismo mes
       * cada inscripción genera exactamente un ingreso de mensualidad
   - v_resumen_mensual: ingresos, egresos y balance por mes.
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Sueldo mensual del personal -------------------------------------- */
IF COL_LENGTH('dbo.personal', 'sueldo_mensual') IS NULL
BEGIN
    ALTER TABLE personal ADD sueldo_mensual DECIMAL(10,2) NULL
        CONSTRAINT chk_personal_sueldo CHECK (sueldo_mensual IS NULL OR sueldo_mensual >= 0);
END
GO
UPDATE p SET sueldo_mensual = CASE c.nombre
        WHEN N'Coach' THEN 3000 WHEN N'Mantenimiento' THEN 2800
        WHEN N'Recepción' THEN 2600 ELSE 2500 END
FROM personal p JOIN categorias_personal c ON c.id = p.categoria_id
WHERE p.sueldo_mensual IS NULL;
GO

/* 2. Tabla movimientos (15.ª tabla) ----------------------------------- */
IF OBJECT_ID(N'dbo.movimientos', N'U') IS NULL
BEGIN
    CREATE TABLE movimientos (
        id              INT IDENTITY(1,1) NOT NULL,
        tipo            VARCHAR(7)    NOT NULL,
        categoria       VARCHAR(20)   NOT NULL,
        concepto        NVARCHAR(200) NOT NULL,
        monto           DECIMAL(10,2) NOT NULL,
        fecha           DATE          NOT NULL CONSTRAINT df_mov_fecha DEFAULT (CAST(SYSDATETIME() AS DATE)),
        metodo_pago     VARCHAR(15)   NOT NULL CONSTRAINT df_mov_metodo DEFAULT ('efectivo'),
        personal_id     INT           NULL,
        periodo         DATE          NULL,      -- mes del sueldo (siempre día 1)
        inscripcion_id  INT           NULL,      -- pago de mensualidad que lo originó
        registrado_por  INT           NOT NULL,
        fecha_registro  DATETIME2(0)  NOT NULL CONSTRAINT df_mov_registro DEFAULT (SYSDATETIME()),
        CONSTRAINT pk_movimientos PRIMARY KEY (id),
        CONSTRAINT chk_mov_tipo      CHECK (tipo IN ('ingreso', 'egreso')),
        CONSTRAINT chk_mov_categoria CHECK (
               (tipo = 'ingreso' AND categoria IN ('mensualidad', 'venta', 'otro_ingreso'))
            OR (tipo = 'egreso'  AND categoria IN ('sueldo', 'alquiler', 'servicios', 'mantenimiento', 'compras', 'otro_gasto'))),
        CONSTRAINT chk_mov_monto     CHECK (monto > 0),
        CONSTRAINT chk_mov_concepto  CHECK (LEN(LTRIM(RTRIM(concepto))) > 0),
        CONSTRAINT chk_mov_metodo    CHECK (metodo_pago IN ('efectivo', 'qr', 'transferencia', 'tarjeta')),
        CONSTRAINT chk_mov_sueldo    CHECK (
               (categoria = 'sueldo'  AND personal_id IS NOT NULL AND periodo IS NOT NULL AND DAY(periodo) = 1)
            OR (categoria <> 'sueldo' AND periodo IS NULL)),
        CONSTRAINT chk_mov_mensualidad CHECK (
               (categoria = 'mensualidad'  AND inscripcion_id IS NOT NULL)
            OR (categoria <> 'mensualidad' AND inscripcion_id IS NULL)),
        CONSTRAINT fk_mov_personal    FOREIGN KEY (personal_id)    REFERENCES personal(id),
        CONSTRAINT fk_mov_inscripcion FOREIGN KEY (inscripcion_id) REFERENCES inscripciones(id),
        CONSTRAINT fk_mov_admin       FOREIGN KEY (registrado_por) REFERENCES administradores(id)
    );
    -- Un sueldo por empleado y por mes
    CREATE UNIQUE INDEX uq_sueldo_mes ON movimientos(personal_id, periodo) WHERE categoria = 'sueldo';
    -- Cada inscripción tiene un solo ingreso
    CREATE UNIQUE INDEX uq_mov_inscripcion ON movimientos(inscripcion_id) WHERE inscripcion_id IS NOT NULL;
    CREATE INDEX ix_movimientos_fecha ON movimientos(fecha, tipo);
END
GO

/* 3. Resumen mensual --------------------------------------------------- */
CREATE OR ALTER VIEW dbo.v_resumen_mensual AS
SELECT DATEFROMPARTS(YEAR(fecha), MONTH(fecha), 1) AS mes,
       SUM(CASE WHEN tipo = 'ingreso' THEN monto ELSE 0 END) AS ingresos,
       SUM(CASE WHEN tipo = 'egreso'  THEN monto ELSE 0 END) AS egresos,
       SUM(CASE WHEN tipo = 'ingreso' THEN monto ELSE -monto END) AS balance,
       COUNT(*) AS movimientos
FROM dbo.movimientos
GROUP BY DATEFROMPARTS(YEAR(fecha), MONTH(fecha), 1);
GO

/* 4. Cada mensualidad ya cobrada pasa al libro de caja ---------------- */
INSERT INTO movimientos (tipo, categoria, concepto, monto, fecha, metodo_pago, inscripcion_id, registrado_por, fecha_registro)
SELECT 'ingreso', 'mensualidad',
       N'Mensualidad ' + CAST(i.meses AS NVARCHAR(3)) + CASE WHEN i.meses = 1 THEN N' mes' ELSE N' meses' END
         + N' · ' + u.nombres + N' ' + u.apellidos + N' (' + u.codigo + N')',
       i.monto, CAST(i.fecha_registro AS DATE), 'efectivo', i.id, i.registrado_por, i.fecha_registro
FROM inscripciones i
JOIN usuarios u ON u.id = i.usuario_id
WHERE i.monto > 0
  AND NOT EXISTS (SELECT 1 FROM movimientos m WHERE m.inscripcion_id = i.id);
GO

/* 5. Movimientos de ejemplo (solo la primera vez) --------------------- */
IF NOT EXISTS (SELECT 1 FROM movimientos WHERE tipo = 'egreso')
BEGIN
    DECLARE @hoy  DATE = CAST(SYSDATETIME() AS DATE);
    DECLARE @mes0 DATE = DATEFROMPARTS(YEAR(@hoy), MONTH(@hoy), 1);   -- este mes
    DECLARE @mes1 DATE = DATEADD(MONTH, -1, @mes0);                    -- mes pasado
    DECLARE @mes2 DATE = DATEADD(MONTH, -2, @mes0);                    -- hace dos meses

    -- Gastos fijos y extra
    INSERT INTO movimientos (tipo, categoria, concepto, monto, fecha, metodo_pago, registrado_por) VALUES
     ('egreso', 'alquiler',      N'Alquiler del local',                       4500, DATEADD(DAY, 2,  @mes2), 'transferencia', 1),
     ('egreso', 'servicios',     N'Luz (ELFEC)',                               580, DATEADD(DAY, 9,  @mes2), 'qr', 1),
     ('egreso', 'servicios',     N'Agua (SEMAPA)',                             160, DATEADD(DAY, 10, @mes2), 'qr', 1),
     ('egreso', 'compras',       N'Mancuernas de 20 kg (par)',                 900, DATEADD(DAY, 18, @mes2), 'efectivo', 1),
     ('egreso', 'alquiler',      N'Alquiler del local',                       4500, DATEADD(DAY, 2,  @mes1), 'transferencia', 1),
     ('egreso', 'servicios',     N'Luz (ELFEC)',                               620, DATEADD(DAY, 9,  @mes1), 'qr', 1),
     ('egreso', 'servicios',     N'Agua (SEMAPA)',                             180, DATEADD(DAY, 10, @mes1), 'qr', 1),
     ('egreso', 'servicios',     N'Internet',                                  250, DATEADD(DAY, 12, @mes1), 'transferencia', 1),
     ('egreso', 'mantenimiento', N'Repuesto de motor para la caminadora 2',    850, DATEADD(DAY, 20, @mes1), 'efectivo', 1),
     ('egreso', 'compras',       N'Productos de limpieza',                     210, DATEADD(DAY, 22, @mes1), 'efectivo', 1),
     ('egreso', 'alquiler',      N'Alquiler del local',                       4500, @mes0,                   'transferencia', 1),
     ('egreso', 'servicios',     N'Internet',                                  250, DATEADD(DAY, 1,  @mes0), 'transferencia', 1),
     ('egreso', 'otro_gasto',    N'Impresión de volantes',                     120, DATEADD(DAY, 2,  @mes0), 'efectivo', 1);

    -- Otros ingresos
    INSERT INTO movimientos (tipo, categoria, concepto, monto, fecha, metodo_pago, registrado_por) VALUES
     ('ingreso', 'otro_ingreso', N'Mensualidades cobradas antes del sistema',    21600, DATEADD(DAY, 5,  @mes2), 'efectivo', 1),
     ('ingreso', 'venta',        N'Venta de agua y bebidas',                       380, DATEADD(DAY, 27, @mes2), 'efectivo', 1),
     ('ingreso', 'otro_ingreso', N'Mensualidades cobradas antes del sistema',    22500, DATEADD(DAY, 3,  @mes1), 'efectivo', 1),
     ('ingreso', 'venta',        N'Venta de suplementos',                          520, DATEADD(DAY, 15, @mes1), 'qr', 1),
     ('ingreso', 'venta',        N'Venta de agua y bebidas',                       410, DATEADD(DAY, 28, @mes1), 'efectivo', 1),
     ('ingreso', 'venta',        N'Venta de agua y bebidas',                       140, @hoy,                    'efectivo', 1);

    -- Sueldos pagados: hace dos meses y el mes pasado (todos los activos)
    INSERT INTO movimientos (tipo, categoria, concepto, monto, fecha, metodo_pago, personal_id, periodo, registrado_por)
    SELECT 'egreso', 'sueldo', N'Sueldo · ' + p.nombres + N' ' + p.apellidos,
           p.sueldo_mensual, DATEADD(DAY, -1, DATEADD(MONTH, 1, m.periodo)), 'transferencia', p.id, m.periodo, 1
    FROM personal p
    CROSS JOIN (VALUES (@mes2), (@mes1)) AS m(periodo)
    WHERE p.estado = 'activo' AND p.sueldo_mensual > 0;
END
GO

PRINT N'Finanzas listas: tabla movimientos, sueldo_mensual y v_resumen_mensual.';
GO

/* Consultas útiles
SELECT * FROM v_resumen_mensual ORDER BY mes DESC;

-- Gastos por categoría del mes actual
SELECT categoria, SUM(monto) AS total FROM movimientos
WHERE tipo = 'egreso' AND fecha >= DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1)
GROUP BY categoria ORDER BY total DESC;

-- Sueldos pendientes este mes
SELECT p.codigo, p.nombres + ' ' + p.apellidos AS empleado, p.sueldo_mensual
FROM personal p
WHERE p.estado = 'activo' AND NOT EXISTS (
    SELECT 1 FROM movimientos m WHERE m.categoria = 'sueldo' AND m.personal_id = p.id
      AND m.periodo = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1));
*/
