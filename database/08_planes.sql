/* =====================================================================
   villagym_db - PLANES DE MEMBRESÍA (migración, no borra datos)
   Ejecutar después de 07_roles_y_seguridad.sql. Se puede ejecutar varias veces.

   - Tabla planes: nombre, cuántos meses cubre y su precio. El administrador
     los crea y cambia el precio desde la app (antes era un precio fijo
     por mes en appsettings.json).
   - inscripciones.plan_id: qué plan se cobró. El monto cobrado se sigue
     guardando en la inscripción, así que cambiar el precio de un plan no
     altera los pagos ya registrados.
   - Un plan con pagos no se borra (FK): se desactiva y deja de ofrecerse.
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Tabla planes ------------------------------------------------------ */
IF OBJECT_ID(N'dbo.planes', N'U') IS NULL
BEGIN
    CREATE TABLE planes (
        id              INT IDENTITY(1,1) NOT NULL,
        nombre          NVARCHAR(60)  NOT NULL,
        meses           TINYINT       NOT NULL,
        precio          DECIMAL(10,2) NOT NULL,
        descripcion     NVARCHAR(200) NULL,
        activo          BIT           NOT NULL CONSTRAINT df_plan_activo DEFAULT (1),
        fecha_creacion  DATETIME2(0)  NOT NULL CONSTRAINT df_plan_fecha  DEFAULT (SYSDATETIME()),
        CONSTRAINT pk_planes        PRIMARY KEY (id),
        CONSTRAINT uq_plan_nombre   UNIQUE (nombre),
        CONSTRAINT chk_plan_meses   CHECK (meses BETWEEN 1 AND 24),
        CONSTRAINT chk_plan_precio  CHECK (precio > 0),
        CONSTRAINT chk_plan_nombre  CHECK (LEN(LTRIM(RTRIM(nombre))) > 0)
    );
END
GO

/* 2. Planes iniciales: los mismos precios que había (Bs 150 por mes) --- */
IF NOT EXISTS (SELECT 1 FROM planes)
    INSERT INTO planes (nombre, meses, precio, descripcion) VALUES
     (N'Mensual',    1,  150.00, N'Acceso libre durante un mes'),
     (N'Bimestral',  2,  300.00, N'Dos meses seguidos'),
     (N'Trimestral', 3,  450.00, N'Tres meses seguidos'),
     (N'Semestral',  6,  900.00, N'Seis meses seguidos'),
     (N'Anual',     12, 1800.00, N'Un año completo');
GO

/* 3. Plan cobrado en cada inscripción ---------------------------------- */
IF COL_LENGTH('dbo.inscripciones', 'plan_id') IS NULL
    ALTER TABLE inscripciones ADD
        plan_id INT NULL CONSTRAINT fk_inscripcion_plan REFERENCES planes(id);
GO
-- Los pagos anteriores quedan asociados al plan de la misma cantidad de meses
UPDATE i SET plan_id = p.id
FROM inscripciones i
JOIN planes p ON p.meses = i.meses
WHERE i.plan_id IS NULL
  AND p.id = (SELECT MIN(p2.id) FROM planes p2 WHERE p2.meses = i.meses);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'ix_inscripciones_plan')
    CREATE INDEX ix_inscripciones_plan ON inscripciones(plan_id);
GO

PRINT N'Planes de membresía listos.';
SELECT p.nombre, p.meses, p.precio, p.activo,
       (SELECT COUNT(*) FROM inscripciones i WHERE i.plan_id = p.id) AS pagos
FROM planes p ORDER BY p.meses, p.precio;
GO
