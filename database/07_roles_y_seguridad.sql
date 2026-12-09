/* =====================================================================
   villagym_db - ROLES Y BLOQUEO DE INICIO DE SESIÓN (migración)
   Ejecutar después de 06_anulaciones.sql. Se puede ejecutar varias veces.

   - Cada cuenta del sistema tiene un rol:
       administrador : todo, incluidas finanzas, personal, evaluaciones y cuentas.
       recepcion     : socios, mensualidades, entradas, jornadas y mantenimiento.
   - Tras 5 contraseñas incorrectas seguidas la cuenta se bloquea 15 minutos
     (intentos_fallidos y bloqueado_hasta).
   - trg_admin_siempre_uno impide quedarse sin ningún administrador activo.
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Rol de cada cuenta ---------------------------------------------- */
IF COL_LENGTH('dbo.administradores', 'rol') IS NULL
BEGIN
    ALTER TABLE administradores ADD
        rol VARCHAR(20) NOT NULL CONSTRAINT df_admin_rol DEFAULT ('recepcion');
END
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'chk_admin_rol')
    ALTER TABLE administradores ADD CONSTRAINT chk_admin_rol CHECK (rol IN ('administrador', 'recepcion'));
GO
-- La cuenta «admin» de los datos de ejemplo es administradora; si no existe,
-- la más antigua pasa a serlo para que nadie quede fuera del sistema.
UPDATE administradores SET rol = 'administrador' WHERE usuario = N'admin';
IF NOT EXISTS (SELECT 1 FROM administradores WHERE rol = 'administrador')
    UPDATE administradores SET rol = 'administrador'
    WHERE id = (SELECT MIN(id) FROM administradores);
GO

/* 2. Bloqueo por intentos fallidos ----------------------------------- */
IF COL_LENGTH('dbo.administradores', 'intentos_fallidos') IS NULL
    ALTER TABLE administradores ADD
        intentos_fallidos TINYINT      NOT NULL CONSTRAINT df_admin_intentos DEFAULT (0),
        bloqueado_hasta   DATETIME2(0) NULL,
        ultimo_acceso     DATETIME2(0) NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'chk_admin_intentos')
    ALTER TABLE administradores ADD CONSTRAINT chk_admin_intentos CHECK (intentos_fallidos BETWEEN 0 AND 5);
GO

/* 3. Siempre debe quedar al menos un administrador activo ------------ */
CREATE OR ALTER TRIGGER trg_admin_siempre_uno
ON administradores
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM administradores WHERE rol = 'administrador' AND activo = 1)
    BEGIN
        RAISERROR (N'Debe quedar al menos un administrador activo.', 16, 1);
        ROLLBACK TRANSACTION;
    END
END;
GO

PRINT N'Roles y bloqueo de inicio de sesión listos.';
SELECT usuario, nombre_completo, rol, activo FROM administradores ORDER BY id;
GO
