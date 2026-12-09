/* =====================================================================
   villagym_db - MENSUALIDADES (migración, no borra datos)
   Ejecutar después de 01_villagym_db.sql. Se puede ejecutar varias veces.

   - Tabla inscripciones: cada pago cubre N meses (fecha_inicio a fecha_fin).
   - Un usuario está al día si tiene una inscripción que cubre la fecha de hoy.
   - sp_actualizar_membresias: inactiva a los usuarios vencidos y avisa
     a los administradores (la app lo ejecuta sola cada 30 minutos).
   - Usuarios de prueba con la mensualidad vencida.
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------
   1. Tabla inscripciones (14.ª tabla)
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.inscripciones', N'U') IS NULL
BEGIN
    CREATE TABLE inscripciones (
        id              INT IDENTITY(1,1) NOT NULL,
        usuario_id      INT           NOT NULL,
        fecha_inicio    DATE          NOT NULL,
        fecha_fin       DATE          NOT NULL,
        meses           TINYINT       NOT NULL,
        monto           DECIMAL(10,2) NOT NULL,
        registrado_por  INT           NOT NULL,
        fecha_registro  DATETIME2(0)  NOT NULL CONSTRAINT df_inscripcion_fecha DEFAULT (SYSDATETIME()),
        CONSTRAINT pk_inscripciones        PRIMARY KEY (id),
        CONSTRAINT chk_inscripcion_meses   CHECK (meses BETWEEN 1 AND 24),
        CONSTRAINT chk_inscripcion_fechas  CHECK (fecha_fin >= fecha_inicio),
        CONSTRAINT chk_inscripcion_monto   CHECK (monto >= 0),
        CONSTRAINT fk_inscripcion_usuario  FOREIGN KEY (usuario_id)     REFERENCES usuarios(id),
        CONSTRAINT fk_inscripcion_admin    FOREIGN KEY (registrado_por) REFERENCES administradores(id)
    );
    CREATE INDEX ix_inscripciones_usuario ON inscripciones(usuario_id, fecha_fin DESC);
END
GO

/* ---------------------------------------------------------------------
   2. Nuevos tipos de aviso
   --------------------------------------------------------------------- */
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'chk_notificacion_tipo')
    ALTER TABLE notificaciones DROP CONSTRAINT chk_notificacion_tipo;
ALTER TABLE notificaciones ADD CONSTRAINT chk_notificacion_tipo CHECK (tipo_evento IN (
    'tercera_entrada', 'reporte_creado', 'reporte_cerrado',
    'jornada_abierta', 'jornada_cerrada', 'evaluacion_registrada',
    'membresia_vencida', 'membresia_renovada'));
GO

/* ---------------------------------------------------------------------
   3. Procedimiento: inactiva a los vencidos y crea los avisos
   --------------------------------------------------------------------- */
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
                      WHERE i.usuario_id = u.id AND @hoy BETWEEN i.fecha_inicio AND i.fecha_fin);

    INSERT INTO notificaciones (administrador_id, tipo_evento, tabla_origen, registro_origen_id, mensaje)
    SELECT a.id, 'membresia_vencida', 'usuarios', v.id,
           N'Se venció la mensualidad de ' + v.nombre + N'; quedó inactivo.'
    FROM @vencidos v CROSS JOIN administradores a
    WHERE a.activo = 1;

    SELECT COUNT(*) AS Value FROM @vencidos;
END
GO

/* ---------------------------------------------------------------------
   4. Regularizar a los usuarios que ya existían (sin inscripciones)
   --------------------------------------------------------------------- */
DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);

-- Activos: un mes desde hoy (150 Bs)
INSERT INTO inscripciones (usuario_id, fecha_inicio, fecha_fin, meses, monto, registrado_por)
SELECT u.id, @hoy, DATEADD(DAY, -1, DATEADD(MONTH, 1, @hoy)), 1, 150, u.registrado_por
FROM usuarios u
WHERE u.estado = 'activo'
  AND NOT EXISTS (SELECT 1 FROM inscripciones i WHERE i.usuario_id = u.id);

-- Inactivos: tuvieron un mes que ya terminó hace tiempo
INSERT INTO inscripciones (usuario_id, fecha_inicio, fecha_fin, meses, monto, registrado_por)
SELECT u.id, DATEADD(MONTH, -3, @hoy), DATEADD(DAY, -1, DATEADD(MONTH, -2, @hoy)), 1, 150, u.registrado_por
FROM usuarios u
WHERE u.estado = 'inactivo'
  AND NOT EXISTS (SELECT 1 FROM inscripciones i WHERE i.usuario_id = u.id);
GO

/* ---------------------------------------------------------------------
   5. Usuarios de prueba con la mensualidad vencida (y uno por vencer)
   --------------------------------------------------------------------- */
DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @prueba TABLE (codigo VARCHAR(20), nombres NVARCHAR(80), apellidos NVARCHAR(80), telefono VARCHAR(20),
                       email NVARCHAR(120), meses TINYINT, fin DATE);
INSERT INTO @prueba VALUES
 ('U-0007', N'Valeria',   N'Rojas Méndez',    '75012345', N'valeria.rojas@correo.test',   1, DATEADD(DAY, -1,  @hoy)),  -- venció ayer
 ('U-0008', N'Diego',     N'Salazar Ortiz',   '76123456', N'diego.salazar@correo.test',   3, DATEADD(DAY, -4,  @hoy)),  -- hace 4 días
 ('U-0009', N'Camila',    N'Torrico Vela',    '77234567', NULL,                           1, DATEADD(DAY, -12, @hoy)),  -- hace 12 días
 ('U-0010', N'Mateo',     N'Gutiérrez Ríos',  '78345678', N'mateo.gutierrez@correo.test', 2, DATEADD(DAY, -35, @hoy)),  -- hace 35 días
 ('U-0011', N'Sebastián', N'Flores Aguilar',  '79456789', NULL,                           6, DATEADD(DAY, -70, @hoy)),  -- hace 70 días
 ('U-0012', N'Ana Lucía', N'Peredo Suárez',   '70567890', N'ana.peredo@correo.test',      1, DATEADD(DAY, 3,   @hoy)),  -- vence en 3 días
 ('U-0013', N'Rodrigo',   N'Vaca Montaño',    '71678901', NULL,                           1, DATEADD(DAY, 6,   @hoy));  -- vence en 6 días

INSERT INTO usuarios (codigo, nombres, apellidos, telefono, email, estado, registrado_por, fecha_registro)
SELECT p.codigo, p.nombres, p.apellidos, p.telefono, p.email, 'activo', 1,
       DATEADD(MONTH, -p.meses, CAST(p.fin AS DATETIME2(0)))
FROM @prueba p
WHERE NOT EXISTS (SELECT 1 FROM usuarios u WHERE u.codigo = p.codigo);

INSERT INTO inscripciones (usuario_id, fecha_inicio, fecha_fin, meses, monto, registrado_por, fecha_registro)
SELECT u.id, DATEADD(DAY, 1, DATEADD(MONTH, -p.meses, p.fin)), p.fin, p.meses, p.meses * 150, 1,
       DATEADD(DAY, 1, DATEADD(MONTH, -p.meses, CAST(p.fin AS DATETIME2(0))))
FROM @prueba p
JOIN usuarios u ON u.codigo = p.codigo
WHERE NOT EXISTS (SELECT 1 FROM inscripciones i WHERE i.usuario_id = u.id);

-- Historial: Diego ya había pagado un mes antes de sus 3 meses
INSERT INTO inscripciones (usuario_id, fecha_inicio, fecha_fin, meses, monto, registrado_por, fecha_registro)
SELECT u.id, DATEADD(MONTH, -1, i.fecha_inicio), DATEADD(DAY, -1, i.fecha_inicio), 1, 150, 1,
       CAST(DATEADD(MONTH, -1, i.fecha_inicio) AS DATETIME2(0))
FROM usuarios u
JOIN inscripciones i ON i.usuario_id = u.id
WHERE u.codigo = 'U-0008'
  AND (SELECT COUNT(*) FROM inscripciones x WHERE x.usuario_id = u.id) = 1;
GO

/* ---------------------------------------------------------------------
   6. Aplicar la regla ahora: los vencidos quedan inactivos
   --------------------------------------------------------------------- */
EXEC dbo.sp_actualizar_membresias;
GO

PRINT N'Mensualidades listas: tabla inscripciones, sp_actualizar_membresias y usuarios de prueba.';
GO

/* Consultas útiles
-- Usuarios con la mensualidad vencida
SELECT u.codigo, u.nombres + ' ' + u.apellidos AS usuario, MAX(i.fecha_fin) AS vencio
FROM usuarios u LEFT JOIN inscripciones i ON i.usuario_id = u.id
GROUP BY u.codigo, u.nombres, u.apellidos
HAVING ISNULL(MAX(i.fecha_fin), '19000101') < CAST(SYSDATETIME() AS DATE);

-- Ingresos por mensualidades del mes actual
SELECT SUM(monto) AS total_bs FROM inscripciones
WHERE fecha_registro >= DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
*/
