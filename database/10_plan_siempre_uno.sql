/* =====================================================================
   villagym_db - SIEMPRE AL MENOS UN PLAN ACTIVO   (migración)
   Ejecutar después de 09_sesiones_refresh.sql. Se puede ejecutar varias veces.

   - trg_plan_siempre_uno impide desactivar o borrar el último plan activo,
     así siempre hay un plan con el que cobrar una mensualidad.
   - No modifica ninguna tabla existente (solo agrega el trigger).
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER dbo.trg_plan_siempre_uno
ON dbo.planes
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM dbo.planes WHERE activo = 1)
        THROW 50020, N'Debe quedar al menos un plan activo.', 1;
END
GO

PRINT N'Regla lista: siempre queda al menos un plan activo (trg_plan_siempre_uno).';
GO

/* Prueba (descomentar; se revierte):
BEGIN TRAN; UPDATE planes SET activo = 0; ROLLBACK;   -- error 50020
*/
