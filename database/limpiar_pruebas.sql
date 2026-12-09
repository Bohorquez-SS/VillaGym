/* Borra los datos que se crearon al probar el sistema (opcional) */
USE villagym_db;
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
IF OBJECT_ID(N'dbo.trg_movimientos_inmutable') IS NOT NULL DISABLE TRIGGER dbo.trg_movimientos_inmutable ON dbo.movimientos;
DELETE m FROM movimientos m JOIN inscripciones i ON i.id = m.inscripcion_id JOIN usuarios u ON u.id = i.usuario_id WHERE u.codigo = 'U-0099';
DELETE i FROM inscripciones i JOIN usuarios u ON u.id = i.usuario_id WHERE u.codigo = 'U-0099';
DELETE n FROM notificaciones n JOIN usuarios u ON u.id = n.registro_origen_id AND n.tabla_origen = 'usuarios' WHERE u.codigo = 'U-0099';
DELETE FROM usuarios WHERE codigo = 'U-0099';
DELETE FROM movimientos WHERE concepto = N'Luz de diciembre (prueba)';
DELETE FROM movimientos WHERE categoria = 'sueldo' AND personal_id = 1 AND periodo = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
IF OBJECT_ID(N'dbo.trg_movimientos_inmutable') IS NOT NULL ENABLE TRIGGER dbo.trg_movimientos_inmutable ON dbo.movimientos;
PRINT N'Datos de prueba eliminados.';
