/* =====================================================================
   villagym_db - ANULACIÓN DE MOVIMIENTOS CON RASTRO (migración)
   Ejecutar después de 05_finanzas.sql. Se puede ejecutar varias veces.

   - Un movimiento nunca se borra ni se modifica: se ANULA, guardando
     quién, cuándo y por qué. Los anulados no cuentan en los totales.
   - Anular un pago de mensualidad anula también su inscripción.
   - El índice de sueldos ignora los anulados (se puede volver a pagar ese mes).
   - trg_movimientos_inmutable hace cumplir la regla desde la base.
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Columnas de anulación ------------------------------------------- */
IF COL_LENGTH('dbo.movimientos', 'anulado') IS NULL
    ALTER TABLE movimientos ADD
        anulado          BIT           NOT NULL CONSTRAINT df_mov_anulado DEFAULT (0),
        anulado_por      INT           NULL CONSTRAINT fk_mov_anulado_por REFERENCES administradores(id),
        fecha_anulacion  DATETIME2(0)  NULL,
        motivo_anulacion NVARCHAR(200) NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'chk_mov_anulacion')
    ALTER TABLE movimientos ADD CONSTRAINT chk_mov_anulacion CHECK (
           (anulado = 0 AND anulado_por IS NULL AND fecha_anulacion IS NULL AND motivo_anulacion IS NULL)
        OR (anulado = 1 AND anulado_por IS NOT NULL AND fecha_anulacion IS NOT NULL
            AND LEN(LTRIM(RTRIM(ISNULL(motivo_anulacion, '')))) >= 5));
GO
IF COL_LENGTH('dbo.inscripciones', 'anulada') IS NULL
    ALTER TABLE inscripciones ADD anulada BIT NOT NULL CONSTRAINT df_inscripcion_anulada DEFAULT (0);
GO

/* 2. Un sueldo por empleado y mes, sin contar los anulados ------------ */
IF EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'uq_sueldo_mes' AND object_id = OBJECT_ID(N'dbo.movimientos'))
    DROP INDEX uq_sueldo_mes ON movimientos;
CREATE UNIQUE INDEX uq_sueldo_mes ON movimientos(personal_id, periodo) WHERE categoria = 'sueldo' AND anulado = 0;
GO

/* 3. Los movimientos no se borran ni se modifican: se anulan ---------- */
CREATE OR ALTER TRIGGER dbo.trg_movimientos_inmutable
ON dbo.movimientos
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    -- DELETE: hay filas en deleted pero no en inserted
    IF EXISTS (SELECT 1 FROM deleted) AND NOT EXISTS (SELECT 1 FROM inserted)
        THROW 50010, N'Los movimientos de caja no se borran: anúlalos indicando el motivo.', 1;

    IF UPDATE(tipo) OR UPDATE(categoria) OR UPDATE(concepto) OR UPDATE(monto) OR UPDATE(fecha)
       OR UPDATE(metodo_pago) OR UPDATE(personal_id) OR UPDATE(periodo) OR UPDATE(inscripcion_id)
       OR UPDATE(registrado_por) OR UPDATE(fecha_registro)
        THROW 50011, N'Los movimientos de caja no se modifican: anula el movimiento y registra uno nuevo.', 1;

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.id = i.id WHERE d.anulado = 1)
        THROW 50012, N'Ese movimiento ya fue anulado.', 1;
END
GO

/* 4. Procedimiento y vista sin los anulados --------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_actualizar_membresias
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);
    DECLARE @vencidos TABLE (id INT, nombre NVARCHAR(170));

    UPDATE u
    SET estado = 'inactivo'
    OUTPUT inserted.id, inserted.nombres + N' ' + inserted.apellidos INTO @vencidos (id, nombre)
    FROM usuarios u
    WHERE u.estado = 'activo'
      AND NOT EXISTS (SELECT 1 FROM inscripciones i
                      WHERE i.usuario_id = u.id AND i.anulada = 0
                        AND @hoy BETWEEN i.fecha_inicio AND i.fecha_fin);

    INSERT INTO notificaciones (administrador_id, tipo_evento, tabla_origen, registro_origen_id, mensaje)
    SELECT a.id, 'membresia_vencida', 'usuarios', v.id,
           N'Se venció la mensualidad de ' + v.nombre + N'; quedó inactivo.'
    FROM @vencidos v CROSS JOIN administradores a
    WHERE a.activo = 1;

    SELECT COUNT(*) AS Value FROM @vencidos;
END
GO

CREATE OR ALTER VIEW dbo.v_resumen_mensual AS
SELECT DATEFROMPARTS(YEAR(fecha), MONTH(fecha), 1) AS mes,
       SUM(CASE WHEN tipo = 'ingreso' THEN monto ELSE 0 END) AS ingresos,
       SUM(CASE WHEN tipo = 'egreso'  THEN monto ELSE 0 END) AS egresos,
       SUM(CASE WHEN tipo = 'ingreso' THEN monto ELSE -monto END) AS balance,
       COUNT(*) AS movimientos
FROM dbo.movimientos
WHERE anulado = 0
GROUP BY DATEFROMPARTS(YEAR(fecha), MONTH(fecha), 1);
GO

PRINT N'Anulaciones listas: columnas de rastro, trg_movimientos_inmutable y uq_sueldo_mes actualizado.';
GO

/* Prueba de la regla (descomentar):
DELETE FROM movimientos WHERE id = 1;                 -- error 50010
UPDATE movimientos SET monto = 1 WHERE id = 1;        -- error 50011
SELECT * FROM movimientos WHERE anulado = 1;          -- rastro de lo anulado
*/
