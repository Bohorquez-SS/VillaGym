/* =====================================================================
   villagym_db - OPINIÓN DE LOS SOCIOS   (migración)
   Ejecutar después de 11_app_socio.sql. Se puede ejecutar varias veces:
   solo crea lo que falta y no duplica datos.

   - calificaciones_coach: el socio califica (1 a 5 estrellas) a los coaches
     que le asignaron una rutina o lo midieron. Una calificación por coach y
     por mes, editable durante ese mes. Es distinta de evaluaciones_personal
     (evaluación interna del administrador por aspectos).
   - sugerencias: buzón del socio para el administrador, por categoría,
     opcionalmente anónimo. El administrador la lee, la responde y puede
     convertirla en un reporte de mantenimiento.
   - Agrega dos tipos de aviso (sugerencia_recibida y calificacion_baja) a
     chk_notificacion_tipo, igual que 04_mensualidades.sql. No cambia las
     columnas de ninguna tabla existente.
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------
   1. Calificaciones de los socios a los coaches
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.calificaciones_coach', N'U') IS NULL
BEGIN
    CREATE TABLE calificaciones_coach (
        id              INT IDENTITY(1,1) NOT NULL,
        usuario_id      INT            NOT NULL,   -- socio que califica
        personal_id     INT            NOT NULL,   -- coach calificado
        periodo         DATE           NOT NULL,   -- primer día del mes calificado
        puntuacion      TINYINT        NOT NULL,
        comentario      NVARCHAR(500)  NULL,
        fecha_creacion  DATETIME2(0)   NOT NULL CONSTRAINT df_calif_fecha DEFAULT (SYSDATETIME()),
        fecha_cambio    DATETIME2(0)   NULL,
        CONSTRAINT pk_calificaciones_coach PRIMARY KEY (id),
        -- una calificación por socio, coach y mes (se edita, no se repite)
        CONSTRAINT uq_calif_socio_coach_mes UNIQUE (usuario_id, personal_id, periodo),
        CONSTRAINT chk_calif_puntuacion CHECK (puntuacion BETWEEN 1 AND 5),
        CONSTRAINT chk_calif_periodo    CHECK (DAY(periodo) = 1),
        CONSTRAINT chk_calif_comentario CHECK (comentario IS NULL OR LEN(LTRIM(RTRIM(comentario))) > 0),
        CONSTRAINT fk_calif_usuario  FOREIGN KEY (usuario_id)  REFERENCES usuarios(id),
        CONSTRAINT fk_calif_personal FOREIGN KEY (personal_id) REFERENCES personal(id)
    );
    CREATE INDEX ix_calif_personal ON calificaciones_coach(personal_id, periodo);
END
GO

/* ---------------------------------------------------------------------
   2. Buzón de sugerencias
      La base guarda siempre al socio (para que vea la respuesta y para
      limitar abusos). Si anonima = 1, la API no muestra su nombre.
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.sugerencias', N'U') IS NULL
BEGIN
    CREATE TABLE sugerencias (
        id               INT IDENTITY(1,1) NOT NULL,
        usuario_id       INT             NOT NULL,
        categoria        VARCHAR(15)     NOT NULL,
        mensaje          NVARCHAR(1000)  NOT NULL,
        anonima          BIT             NOT NULL CONSTRAINT df_sug_anonima DEFAULT (0),
        estado           VARCHAR(12)     NOT NULL CONSTRAINT df_sug_estado  DEFAULT ('nueva'),
        fecha            DATETIME2(0)    NOT NULL CONSTRAINT df_sug_fecha   DEFAULT (SYSDATETIME()),
        respuesta        NVARCHAR(1000)  NULL,
        respondida_por   INT             NULL,
        fecha_respuesta  DATETIME2(0)    NULL,
        respuesta_vista  BIT             NOT NULL CONSTRAINT df_sug_vista DEFAULT (0),  -- el socio ya la vio
        reporte_id       INT             NULL,     -- reporte de mantenimiento creado a partir de ella
        CONSTRAINT pk_sugerencias PRIMARY KEY (id),
        CONSTRAINT chk_sug_categoria CHECK (categoria IN (
            'instalaciones', 'maquinas', 'limpieza', 'horarios', 'atencion', 'coaches', 'otro')),
        CONSTRAINT chk_sug_estado  CHECK (estado IN ('nueva', 'leida', 'respondida')),
        CONSTRAINT chk_sug_mensaje CHECK (LEN(LTRIM(RTRIM(mensaje))) >= 10),
        -- la respuesta, quién respondió y cuándo existen solo si está respondida
        CONSTRAINT chk_sug_respuesta CHECK (
            (estado = 'respondida' AND respuesta IS NOT NULL AND respondida_por IS NOT NULL AND fecha_respuesta IS NOT NULL)
         OR (estado <> 'respondida' AND respuesta IS NULL AND respondida_por IS NULL AND fecha_respuesta IS NULL)),
        CONSTRAINT chk_sug_fechas CHECK (fecha_respuesta IS NULL OR fecha_respuesta >= fecha),
        CONSTRAINT fk_sug_usuario FOREIGN KEY (usuario_id)     REFERENCES usuarios(id),
        CONSTRAINT fk_sug_admin   FOREIGN KEY (respondida_por) REFERENCES administradores(id),
        CONSTRAINT fk_sug_reporte FOREIGN KEY (reporte_id)     REFERENCES reportes_mantenimiento(id)
    );
    CREATE INDEX ix_sug_estado  ON sugerencias(estado, fecha DESC);
    CREATE INDEX ix_sug_usuario ON sugerencias(usuario_id, fecha DESC);
    -- un reporte de mantenimiento sale de una sola sugerencia
    CREATE UNIQUE INDEX uq_sug_reporte ON sugerencias(reporte_id) WHERE reporte_id IS NOT NULL;
END
GO

/* ---------------------------------------------------------------------
   3. Nuevos tipos de aviso para el administrador
   --------------------------------------------------------------------- */
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = N'chk_notificacion_tipo')
    ALTER TABLE notificaciones DROP CONSTRAINT chk_notificacion_tipo;
ALTER TABLE notificaciones ADD CONSTRAINT chk_notificacion_tipo CHECK (tipo_evento IN (
    'tercera_entrada', 'reporte_creado', 'reporte_cerrado',
    'jornada_abierta', 'jornada_cerrada', 'evaluacion_registrada',
    'membresia_vencida', 'membresia_renovada',
    'sugerencia_recibida', 'calificacion_baja'));
GO

/* ---------------------------------------------------------------------
   4. Vista: promedio de los socios por coach y mes (para informes)
   --------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_calificacion_coach_mes AS
SELECT c.personal_id,
       p.nombres + N' ' + p.apellidos      AS coach,
       c.periodo,
       COUNT(*)                            AS calificaciones,
       CAST(AVG(CAST(c.puntuacion AS DECIMAL(4,2))) AS DECIMAL(3,2)) AS promedio
FROM calificaciones_coach c
JOIN personal p ON p.id = c.personal_id
GROUP BY c.personal_id, p.nombres, p.apellidos, c.periodo;
GO

/* ---------------------------------------------------------------------
   5. Datos de prueba (ficticios; solo con los socios y coaches de ejemplo
      y solo si todavía no hay datos)
   --------------------------------------------------------------------- */
DECLARE @hoy     DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @mes     DATE = DATEFROMPARTS(YEAR(@hoy), MONTH(@hoy), 1);
DECLARE @mesAnt  DATE = DATEADD(MONTH, -1, @mes);
DECLARE @admin   INT  = (SELECT TOP 1 id FROM administradores WHERE usuario = N'admin');
DECLARE @andres  INT  = (SELECT id FROM personal WHERE codigo = 'P-001' AND email LIKE N'%.test');
DECLARE @carla   INT  = (SELECT id FROM usuarios WHERE codigo = 'U-0001' AND email LIKE N'%.test');
DECLARE @valeria INT  = (SELECT id FROM usuarios WHERE codigo = 'U-0007' AND (email IS NULL OR email LIKE N'%.test'));
DECLARE @camila  INT  = (SELECT id FROM usuarios WHERE codigo = 'U-0009' AND (email IS NULL OR email LIKE N'%.test'));
DECLARE @ana     INT  = (SELECT id FROM usuarios WHERE codigo = 'U-0012' AND (email IS NULL OR email LIKE N'%.test'));

-- Calificaciones del mes pasado (este mes Carla todavía puede calificar a Andrés)
IF @andres IS NOT NULL AND NOT EXISTS (SELECT 1 FROM calificaciones_coach)
BEGIN
    IF @carla IS NOT NULL
        INSERT INTO calificaciones_coach (usuario_id, personal_id, periodo, puntuacion, comentario, fecha_creacion)
        VALUES (@carla, @andres, @mesAnt, 5, N'Explica muy bien cada ejercicio y corrige la postura.', DATEADD(DAY, 20, CAST(@mesAnt AS DATETIME2(0))));
    IF @camila IS NOT NULL
        INSERT INTO calificaciones_coach (usuario_id, personal_id, periodo, puntuacion, comentario, fecha_creacion)
        VALUES (@camila, @andres, @mesAnt, 4, NULL, DATEADD(DAY, 12, CAST(@mesAnt AS DATETIME2(0))));
END

IF NOT EXISTS (SELECT 1 FROM sugerencias)
BEGIN
    -- respondida: Carla puede ver la respuesta en la app
    IF @carla IS NOT NULL AND @admin IS NOT NULL
        INSERT INTO sugerencias (usuario_id, categoria, mensaje, estado, fecha, respuesta, respondida_por, fecha_respuesta)
        VALUES (@carla, 'horarios', N'¿Podrían abrir media hora antes los sábados? A las 7:00 ya hay gente esperando.',
                'respondida', DATEADD(DAY, -6, SYSDATETIME()),
                N'¡Gracias por la idea! Desde el próximo mes los sábados abrimos a las 6:30.', @admin, DATEADD(DAY, -5, SYSDATETIME()));
    -- nueva y anónima: el administrador no ve quién la envió
    IF @valeria IS NOT NULL
        INSERT INTO sugerencias (usuario_id, categoria, mensaje, anonima, fecha)
        VALUES (@valeria, 'limpieza', N'Los vestidores de mujeres se quedan sin papel y jabón en la tarde.', 1, DATEADD(HOUR, -20, SYSDATETIME()));
    -- nueva: sirve para convertirla en un reporte de mantenimiento
    IF @ana IS NOT NULL
        INSERT INTO sugerencias (usuario_id, categoria, mensaje, fecha)
        VALUES (@ana, 'maquinas', N'La caminadora del fondo hace un ruido fuerte cuando pasa de 8 km/h.', DATEADD(HOUR, -3, SYSDATETIME()));
END
GO

PRINT N'Opinión de los socios lista (calificaciones_coach, sugerencias y nuevos tipos de aviso).';
GO
