/* =====================================================================
   villagym_db - SESIONES DE LA API (refresh tokens)   (migración)
   Ejecutar después de 08_planes.sql. Se puede ejecutar varias veces.

   - La API entrega un token de acceso corto (JWT) y un refresh token.
   - Aquí se guarda SOLO el hash SHA-256 del refresh token, nunca el token.
   - Al renovar se revoca el anterior y se crea uno nuevo (rotación).
   - Desactivar una cuenta o cambiar su contraseña revoca sus sesiones.
   - No modifica ninguna tabla existente.
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'dbo.sesiones_api', N'U') IS NULL
BEGIN
    CREATE TABLE sesiones_api (
        id                INT IDENTITY(1,1) NOT NULL,
        administrador_id  INT           NOT NULL,
        token_hash        CHAR(64)      NOT NULL,          -- SHA-256 en hexadecimal
        fecha_creacion    DATETIME2(0)  NOT NULL CONSTRAINT df_sesion_fecha DEFAULT (SYSDATETIME()),
        fecha_expiracion  DATETIME2(0)  NOT NULL,
        fecha_revocacion  DATETIME2(0)  NULL,
        dispositivo       NVARCHAR(150) NULL,              -- p. ej. «web» o «android»
        CONSTRAINT pk_sesiones_api       PRIMARY KEY (id),
        CONSTRAINT uq_sesion_token       UNIQUE (token_hash),
        CONSTRAINT chk_sesion_expiracion CHECK (fecha_expiracion > fecha_creacion),
        CONSTRAINT chk_sesion_revocacion CHECK (fecha_revocacion IS NULL OR fecha_revocacion >= fecha_creacion),
        CONSTRAINT fk_sesion_admin       FOREIGN KEY (administrador_id) REFERENCES administradores(id)
    );
    CREATE INDEX ix_sesiones_admin ON sesiones_api(administrador_id) WHERE fecha_revocacion IS NULL;
END
GO

PRINT N'Sesiones de la API listas (tabla sesiones_api).';
GO
