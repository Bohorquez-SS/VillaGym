/* =====================================================================
   villagym_db  -  VillaGym: sistema de gestión de gimnasio (versión Flutter)
   Motor: SQL Server 2019 o superior (Express / Developer)
   Materia: Programación Móvil III  -  Bohorquez Suarez Santiago · Bustos Franco David · Condori Quiñonez Sebastián · Mollo Chambi Kevin

   Crea la base, las 13 tablas, sus restricciones y datos ficticios.
   Ejecutar completo en SSMS (F5). ¡Borra la base si ya existe!
   ===================================================================== */

USE master;
GO
IF DB_ID(N'villagym_db') IS NOT NULL
BEGIN
    ALTER DATABASE villagym_db SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE villagym_db;
END
GO
CREATE DATABASE villagym_db;
GO
USE villagym_db;
GO
-- Los índices filtrados exigen estas opciones activas
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------
   1. administradores
   --------------------------------------------------------------------- */
CREATE TABLE administradores (
    id               INT IDENTITY(1,1) NOT NULL,
    usuario          NVARCHAR(50)  NOT NULL,
    nombre_completo  NVARCHAR(120) NOT NULL,
    email            NVARCHAR(120) NOT NULL,
    hash_contrasena  NVARCHAR(255) NOT NULL,   -- nunca texto plano (PasswordHasher de ASP.NET Core)
    activo           BIT           NOT NULL CONSTRAINT df_admin_activo DEFAULT (1),
    fecha_creacion   DATETIME2(0)  NOT NULL CONSTRAINT df_admin_fecha  DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_administradores PRIMARY KEY (id),
    CONSTRAINT uq_admin_usuario   UNIQUE (usuario),
    CONSTRAINT uq_admin_email     UNIQUE (email),
    CONSTRAINT chk_admin_email    CHECK (email LIKE '%_@_%._%')
);
GO

/* ---------------------------------------------------------------------
   2. archivos  (solo metadatos; el archivo vive en una carpeta fuera de wwwroot)
   --------------------------------------------------------------------- */
CREATE TABLE archivos (
    id               INT IDENTITY(1,1) NOT NULL,
    nombre_original  NVARCHAR(255) NOT NULL,
    nombre_guardado  VARCHAR(100)  NOT NULL,
    ruta_relativa    VARCHAR(300)  NOT NULL,
    tipo_mime        VARCHAR(50)   NOT NULL,
    tamano_bytes     INT           NOT NULL,
    categoria        VARCHAR(30)   NOT NULL,
    subido_por       INT           NOT NULL,
    fecha_subida     DATETIME2(0)  NOT NULL CONSTRAINT df_archivo_fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_archivos              PRIMARY KEY (id),
    CONSTRAINT uq_archivo_nombre_guardado UNIQUE (nombre_guardado),
    CONSTRAINT chk_archivo_tipo      CHECK (tipo_mime IN ('image/jpeg', 'image/png', 'application/pdf')),
    CONSTRAINT chk_archivo_tamano    CHECK (tamano_bytes > 0 AND tamano_bytes <= 5242880),   -- 5 MB
    CONSTRAINT chk_archivo_categoria CHECK (categoria IN ('foto_usuario', 'foto_personal', 'certificado', 'adjunto_reporte')),
    CONSTRAINT fk_archivo_admin      FOREIGN KEY (subido_por) REFERENCES administradores(id)
);
GO

/* ---------------------------------------------------------------------
   3. usuarios (socios)
   --------------------------------------------------------------------- */
CREATE TABLE usuarios (
    id               INT IDENTITY(1,1) NOT NULL,
    codigo           VARCHAR(20)   NOT NULL,
    nombres          NVARCHAR(80)  NOT NULL,
    apellidos        NVARCHAR(80)  NOT NULL,
    telefono         VARCHAR(20)   NULL,
    email            NVARCHAR(120) NULL,
    fecha_nacimiento DATE          NULL,
    estado           VARCHAR(10)   NOT NULL CONSTRAINT df_usuario_estado DEFAULT ('activo'),
    foto_perfil_id   INT           NULL,
    registrado_por   INT           NOT NULL,
    fecha_registro   DATETIME2(0)  NOT NULL CONSTRAINT df_usuario_fecha DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_usuarios         PRIMARY KEY (id),
    CONSTRAINT uq_usuario_codigo   UNIQUE (codigo),
    CONSTRAINT chk_usuario_estado  CHECK (estado IN ('activo', 'inactivo')),
    CONSTRAINT fk_usuario_foto     FOREIGN KEY (foto_perfil_id) REFERENCES archivos(id),
    CONSTRAINT fk_usuario_admin    FOREIGN KEY (registrado_por) REFERENCES administradores(id)
);
GO
-- 1:1 opcional: una foto pertenece a un solo usuario (UNIQUE que ignora los NULL)
CREATE UNIQUE INDEX uq_usuario_foto ON usuarios(foto_perfil_id) WHERE foto_perfil_id IS NOT NULL;
GO

/* ---------------------------------------------------------------------
   4. categorias_personal
   --------------------------------------------------------------------- */
CREATE TABLE categorias_personal (
    id           INT IDENTITY(1,1) NOT NULL,
    nombre       NVARCHAR(40)  NOT NULL,
    descripcion  NVARCHAR(200) NULL,
    activa       BIT           NOT NULL CONSTRAINT df_categoria_activa DEFAULT (1),
    CONSTRAINT pk_categorias_personal PRIMARY KEY (id),
    CONSTRAINT uq_categoria_nombre    UNIQUE (nombre)
);
GO

/* ---------------------------------------------------------------------
   5. personal
   --------------------------------------------------------------------- */
CREATE TABLE personal (
    id              INT IDENTITY(1,1) NOT NULL,
    codigo          VARCHAR(20)   NOT NULL,
    nombres         NVARCHAR(80)  NOT NULL,
    apellidos       NVARCHAR(80)  NOT NULL,
    categoria_id    INT           NOT NULL,
    telefono        VARCHAR(20)   NULL,
    email           NVARCHAR(120) NULL,
    fecha_ingreso   DATE          NOT NULL,
    estado          VARCHAR(10)   NOT NULL CONSTRAINT df_personal_estado DEFAULT ('activo'),
    foto_perfil_id  INT           NULL,
    CONSTRAINT pk_personal          PRIMARY KEY (id),
    CONSTRAINT uq_personal_codigo   UNIQUE (codigo),
    CONSTRAINT chk_personal_estado  CHECK (estado IN ('activo', 'inactivo')),
    CONSTRAINT fk_personal_categoria FOREIGN KEY (categoria_id)   REFERENCES categorias_personal(id),
    CONSTRAINT fk_personal_foto      FOREIGN KEY (foto_perfil_id) REFERENCES archivos(id)
);
GO
CREATE UNIQUE INDEX uq_personal_foto ON personal(foto_perfil_id) WHERE foto_perfil_id IS NOT NULL;
GO

/* ---------------------------------------------------------------------
   6. certificados_personal
   --------------------------------------------------------------------- */
CREATE TABLE certificados_personal (
    id             INT IDENTITY(1,1) NOT NULL,
    personal_id    INT           NOT NULL,
    titulo         NVARCHAR(150) NOT NULL,
    institucion    NVARCHAR(150) NOT NULL,
    fecha_emision  DATE          NOT NULL,
    archivo_id     INT           NOT NULL,
    CONSTRAINT pk_certificados_personal PRIMARY KEY (id),
    CONSTRAINT uq_certificado_archivo   UNIQUE (archivo_id),
    CONSTRAINT fk_certificado_personal  FOREIGN KEY (personal_id) REFERENCES personal(id),
    CONSTRAINT fk_certificado_archivo   FOREIGN KEY (archivo_id)  REFERENCES archivos(id)
);
GO

/* ---------------------------------------------------------------------
   7. asistencias_usuarios  (solo entrada, máximo 3 por día)
   --------------------------------------------------------------------- */
CREATE TABLE asistencias_usuarios (
    id                  INT IDENTITY(1,1) NOT NULL,
    usuario_id          INT          NOT NULL,
    fecha               DATE         NOT NULL,
    numero_entrada      TINYINT      NOT NULL,
    fecha_hora_entrada  DATETIME2(0) NOT NULL CONSTRAINT df_asistencia_hora DEFAULT (SYSDATETIME()),
    registrado_por      INT          NOT NULL,
    CONSTRAINT pk_asistencias_usuarios PRIMARY KEY (id),
    CONSTRAINT chk_numero_entrada      CHECK (numero_entrada BETWEEN 1 AND 3),
    CONSTRAINT uq_usuario_dia_entrada  UNIQUE (usuario_id, fecha, numero_entrada),
    CONSTRAINT chk_asistencia_fecha    CHECK (fecha = CAST(fecha_hora_entrada AS DATE)),
    CONSTRAINT fk_asistencia_usuario   FOREIGN KEY (usuario_id)     REFERENCES usuarios(id),
    CONSTRAINT fk_asistencia_admin     FOREIGN KEY (registrado_por) REFERENCES administradores(id)
    -- Sin columna de salida: los usuarios solo registran entrada.
);
GO
CREATE INDEX ix_asistencias_fecha ON asistencias_usuarios(fecha);
GO

/* ---------------------------------------------------------------------
   8. jornadas_personal  (una sola jornada abierta por empleado)
   --------------------------------------------------------------------- */
CREATE TABLE jornadas_personal (
    id                     INT IDENTITY(1,1) NOT NULL,
    personal_id            INT          NOT NULL,
    fecha_hora_entrada     DATETIME2(0) NOT NULL,
    fecha_hora_salida      DATETIME2(0) NULL,          -- NULL = jornada abierta
    registrado_entrada_por INT          NOT NULL,
    registrado_salida_por  INT          NULL,
    CONSTRAINT pk_jornadas_personal  PRIMARY KEY (id),
    CONSTRAINT chk_salida_posterior  CHECK (fecha_hora_salida IS NULL OR fecha_hora_salida > fecha_hora_entrada),
    CONSTRAINT chk_salida_registrada CHECK ((fecha_hora_salida IS NULL AND registrado_salida_por IS NULL)
                                         OR (fecha_hora_salida IS NOT NULL AND registrado_salida_por IS NOT NULL)),
    CONSTRAINT fk_jornada_personal     FOREIGN KEY (personal_id)            REFERENCES personal(id),
    CONSTRAINT fk_jornada_admin_entrada FOREIGN KEY (registrado_entrada_por) REFERENCES administradores(id),
    CONSTRAINT fk_jornada_admin_salida  FOREIGN KEY (registrado_salida_por)  REFERENCES administradores(id)
);
GO
-- Índice único filtrado: solo considera las jornadas abiertas.
-- (En SQL Server un UNIQUE normal admite un solo NULL, por eso no se usa la columna generada de MariaDB.)
CREATE UNIQUE INDEX uq_una_jornada_abierta ON jornadas_personal(personal_id) WHERE fecha_hora_salida IS NULL;
CREATE INDEX ix_jornadas_personal_entrada ON jornadas_personal(personal_id, fecha_hora_entrada);
GO

/* ---------------------------------------------------------------------
   9. aspectos_evaluacion
   --------------------------------------------------------------------- */
CREATE TABLE aspectos_evaluacion (
    id      INT IDENTITY(1,1) NOT NULL,
    nombre  NVARCHAR(60) NOT NULL,
    activo  BIT          NOT NULL CONSTRAINT df_aspecto_activo DEFAULT (1),
    CONSTRAINT pk_aspectos_evaluacion PRIMARY KEY (id),
    CONSTRAINT uq_aspecto_nombre      UNIQUE (nombre)
);
GO

/* ---------------------------------------------------------------------
   10. evaluaciones_personal  (N:M personal - aspectos)
   --------------------------------------------------------------------- */
CREATE TABLE evaluaciones_personal (
    id                INT IDENTITY(1,1) NOT NULL,
    personal_id       INT           NOT NULL,
    administrador_id  INT           NOT NULL,
    aspecto_id        INT           NOT NULL,
    puntuacion        TINYINT       NOT NULL,
    comentario        NVARCHAR(500) NOT NULL,
    fecha             DATE          NOT NULL CONSTRAINT df_evaluacion_fecha DEFAULT (CAST(SYSDATETIME() AS DATE)),
    CONSTRAINT pk_evaluaciones_personal PRIMARY KEY (id),
    CONSTRAINT chk_puntuacion  CHECK (puntuacion BETWEEN 1 AND 5),
    CONSTRAINT chk_comentario  CHECK (LEN(LTRIM(RTRIM(comentario))) > 0),
    CONSTRAINT fk_evaluacion_personal FOREIGN KEY (personal_id)      REFERENCES personal(id),
    CONSTRAINT fk_evaluacion_admin    FOREIGN KEY (administrador_id) REFERENCES administradores(id),
    CONSTRAINT fk_evaluacion_aspecto  FOREIGN KEY (aspecto_id)       REFERENCES aspectos_evaluacion(id)
);
GO
CREATE INDEX ix_evaluaciones_personal ON evaluaciones_personal(personal_id, aspecto_id);
GO

/* ---------------------------------------------------------------------
   11. reportes_mantenimiento
   --------------------------------------------------------------------- */
CREATE TABLE reportes_mantenimiento (
    id             INT IDENTITY(1,1) NOT NULL,
    codigo         VARCHAR(20)    NOT NULL,
    titulo         NVARCHAR(150)  NOT NULL,
    descripcion    NVARCHAR(1000) NOT NULL,
    area           NVARCHAR(60)   NOT NULL,
    equipo         NVARCHAR(100)  NULL,
    prioridad      VARCHAR(10)    NOT NULL CONSTRAINT df_reporte_prioridad DEFAULT ('media'),
    estado         VARCHAR(12)    NOT NULL CONSTRAINT df_reporte_estado    DEFAULT ('abierto'),
    reportado_por  INT            NOT NULL,
    asignado_a     INT            NULL,
    fecha_reporte  DATETIME2(0)   NOT NULL CONSTRAINT df_reporte_fecha DEFAULT (SYSDATETIME()),
    fecha_cierre   DATETIME2(0)   NULL,
    CONSTRAINT pk_reportes_mantenimiento PRIMARY KEY (id),
    CONSTRAINT uq_reporte_codigo   UNIQUE (codigo),
    CONSTRAINT chk_reporte_prioridad CHECK (prioridad IN ('baja', 'media', 'alta')),
    CONSTRAINT chk_reporte_estado    CHECK (estado IN ('abierto', 'en_proceso', 'cerrado')),
    -- fecha_cierre solo existe si el reporte está cerrado
    CONSTRAINT chk_reporte_cierre    CHECK ((estado = 'cerrado' AND fecha_cierre IS NOT NULL)
                                         OR (estado <> 'cerrado' AND fecha_cierre IS NULL)),
    CONSTRAINT chk_reporte_fechas    CHECK (fecha_cierre IS NULL OR fecha_cierre >= fecha_reporte),
    CONSTRAINT fk_reporte_reportado  FOREIGN KEY (reportado_por) REFERENCES personal(id),
    CONSTRAINT fk_reporte_asignado   FOREIGN KEY (asignado_a)    REFERENCES personal(id)
);
GO

/* ---------------------------------------------------------------------
   12. adjuntos_reporte
   --------------------------------------------------------------------- */
CREATE TABLE adjuntos_reporte (
    reporte_id   INT           NOT NULL,
    archivo_id   INT           NOT NULL,
    descripcion  NVARCHAR(200) NULL,
    CONSTRAINT pk_adjuntos_reporte PRIMARY KEY (reporte_id, archivo_id),
    CONSTRAINT uq_adjunto_archivo  UNIQUE (archivo_id),
    CONSTRAINT fk_adjunto_reporte  FOREIGN KEY (reporte_id) REFERENCES reportes_mantenimiento(id),
    CONSTRAINT fk_adjunto_archivo  FOREIGN KEY (archivo_id) REFERENCES archivos(id)
);
GO

/* ---------------------------------------------------------------------
   13. notificaciones  (simuladas, internas)
   --------------------------------------------------------------------- */
CREATE TABLE notificaciones (
    id                  INT IDENTITY(1,1) NOT NULL,
    administrador_id    INT           NOT NULL,
    tipo_evento         VARCHAR(30)   NOT NULL,
    tabla_origen        VARCHAR(50)   NOT NULL,
    registro_origen_id  INT           NOT NULL,
    mensaje             NVARCHAR(300) NOT NULL,
    fecha_hora          DATETIME2(0)  NOT NULL CONSTRAINT df_notificacion_fecha DEFAULT (SYSDATETIME()),
    leida               BIT           NOT NULL CONSTRAINT df_notificacion_leida DEFAULT (0),
    CONSTRAINT pk_notificaciones PRIMARY KEY (id),
    CONSTRAINT chk_notificacion_tipo CHECK (tipo_evento IN (
        'tercera_entrada', 'reporte_creado', 'reporte_cerrado',
        'jornada_abierta', 'jornada_cerrada', 'evaluacion_registrada')),
    CONSTRAINT fk_notificacion_admin FOREIGN KEY (administrador_id) REFERENCES administradores(id)
);
GO
CREATE INDEX ix_notificaciones_admin ON notificaciones(administrador_id, leida, fecha_hora DESC);
GO

/* =====================================================================
   DATOS DE EJEMPLO (ficticios)
   Contraseñas:  admin / Admin123*      recepcion / Recepcion123*
   ===================================================================== */
INSERT INTO administradores (usuario, nombre_completo, email, hash_contrasena) VALUES
 (N'admin',     N'Administrador General', N'admin@gimnasio.test',
  N'AQAAAAIAAYagAAAAEPFrBxsI+8yGiz/paE7DKcZxAIlMZlvie78Hb7meUgEdpQD5xvE9MoawQUl22uZaUg=='),
 (N'recepcion', N'Recepción Turno Mañana', N'recepcion@gimnasio.test',
  N'AQAAAAIAAYagAAAAENrRciypcCy/kMuA/khPOUNdk3Yp5KUIfYpkx+/oJeb5yaVX/wdeual1KM2wvcfJ8A==');

INSERT INTO categorias_personal (nombre, descripcion) VALUES
 (N'Coach',         N'Entrenadores de sala y clases'),
 (N'Limpieza',      N'Personal de limpieza de instalaciones'),
 (N'Mantenimiento', N'Reparación de máquinas e instalaciones'),
 (N'Recepción',     N'Atención en recepción y registro de entradas');

INSERT INTO aspectos_evaluacion (nombre) VALUES
 (N'Puntualidad'), (N'Atención al usuario'), (N'Calidad del trabajo'),
 (N'Limpieza y orden'), (N'Trabajo en equipo');

INSERT INTO usuarios (codigo, nombres, apellidos, telefono, email, fecha_nacimiento, estado, registrado_por) VALUES
 ('U-0001', N'Carla',   N'Mendoza Rojas',  '70011223', N'carla.mendoza@correo.test', '1999-04-12', 'activo',   1),
 ('U-0002', N'Jorge',   N'Vargas Peña',    '71122334', N'jorge.vargas@correo.test',  '1995-09-30', 'activo',   1),
 ('U-0003', N'Lucía',   N'Fernández Soto', '72233445', NULL,                         NULL,         'activo',   2),
 ('U-0004', N'Marco',   N'Quispe Choque',  '73344556', N'marco.quispe@correo.test',  '2001-01-05', 'activo',   2),
 ('U-0005', N'Daniela', N'Arce Gutiérrez', '74455667', NULL,                         '1990-11-22', 'inactivo', 1);

INSERT INTO personal (codigo, nombres, apellidos, categoria_id, telefono, email, fecha_ingreso) VALUES
 ('P-001', N'Andrés',  N'Rocha Salinas',  1, '75566778', N'andres.rocha@gimnasio.test', '2024-02-01'),
 ('P-002', N'Paola',   N'Céspedes Luna',  1, '76677889', N'paola.cespedes@gimnasio.test', '2025-06-15'),
 ('P-003', N'Rubén',   N'Mamani Torrez',  2, '77788990', NULL, '2023-08-20'),
 ('P-004', N'Wilson',  N'Ortiz Camacho',  3, '78899001', NULL, '2022-11-03'),
 ('P-005', N'Sofía',   N'Paredes Vaca',   4, '79900112', N'sofia.paredes@gimnasio.test', '2025-01-10');

-- Asistencias: Carla ya tiene 2 entradas hoy, Jorge 1; Carla tuvo 3 ayer.
DECLARE @hoy  DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @ayer DATE = DATEADD(DAY, -1, @hoy);
-- @base = hace 2 horas (o las 00:00 de hoy si eso cae en el día anterior)
DECLARE @base DATETIME2(0) = DATEADD(MINUTE, -120, CAST(SYSDATETIME() AS DATETIME2(0)));
IF @base < CAST(@hoy AS DATETIME2(0)) SET @base = CAST(@hoy AS DATETIME2(0));
INSERT INTO asistencias_usuarios (usuario_id, fecha, numero_entrada, fecha_hora_entrada, registrado_por) VALUES
 (1, @ayer, 1, DATEADD(HOUR,  7, CAST(@ayer AS DATETIME2(0))), 2),
 (1, @ayer, 2, DATEADD(HOUR, 12, CAST(@ayer AS DATETIME2(0))), 2),
 (1, @ayer, 3, DATEADD(HOUR, 19, CAST(@ayer AS DATETIME2(0))), 1),
 (2, @ayer, 1, DATEADD(HOUR,  8, CAST(@ayer AS DATETIME2(0))), 2),
 (1, @hoy,  1, DATEADD(MINUTE,  1, @base), 2),
 (1, @hoy,  2, DATEADD(MINUTE, 40, @base), 2),
 (2, @hoy,  1, DATEADD(MINUTE, 50, @base), 1);

-- Jornadas: ayer cerradas; hoy Andrés y Sofía tienen jornada abierta.
INSERT INTO jornadas_personal (personal_id, fecha_hora_entrada, fecha_hora_salida, registrado_entrada_por, registrado_salida_por) VALUES
 (1, DATEADD(HOUR, 6, CAST(@ayer AS DATETIME2(0))), DATEADD(HOUR, 14, CAST(@ayer AS DATETIME2(0))), 1, 1),
 (3, DATEADD(HOUR, 7, CAST(@ayer AS DATETIME2(0))), DATEADD(HOUR, 15, CAST(@ayer AS DATETIME2(0))), 2, 2),
 (5, DATEADD(HOUR, 6, CAST(@ayer AS DATETIME2(0))), DATEADD(HOUR, 13, CAST(@ayer AS DATETIME2(0))), 2, 1),
 (1, DATEADD(MINUTE, 5, @base), NULL, 1, NULL),
 (5, DATEADD(MINUTE, 6, @base), NULL, 2, NULL);

INSERT INTO evaluaciones_personal (personal_id, administrador_id, aspecto_id, puntuacion, comentario, fecha) VALUES
 (1, 1, 1, 5, N'Siempre llega antes de su turno.',              DATEADD(DAY, -20, @hoy)),
 (1, 1, 2, 4, N'Buena atención, puede mejorar el seguimiento.', DATEADD(DAY, -20, @hoy)),
 (2, 1, 2, 5, N'Muy valorada por los socios.',                  DATEADD(DAY, -15, @hoy)),
 (3, 1, 4, 3, N'Faltó limpiar vestuarios el viernes.',          DATEADD(DAY, -10, @hoy)),
 (4, 1, 3, 4, N'Reparó la caminadora 2 en un día.',             DATEADD(DAY,  -5, @hoy)),
 (5, 2, 1, 4, N'Puntual en la apertura.',                       DATEADD(DAY,  -2, @hoy));

INSERT INTO reportes_mantenimiento (codigo, titulo, descripcion, area, equipo, prioridad, estado, reportado_por, asignado_a, fecha_reporte, fecha_cierre) VALUES
 ('R-0001', N'Caminadora 2 no enciende', N'La caminadora se apaga al subir la velocidad.', N'Sala de cardio', N'Caminadora 2', 'alta',  'cerrado',    1, 4, DATEADD(DAY, -7, SYSDATETIME()), DATEADD(DAY, -6, SYSDATETIME())),
 ('R-0002', N'Fuga en ducha 3',          N'Gotea agua constantemente en el vestuario de varones.', N'Vestuarios', NULL, 'media', 'en_proceso', 3, 4, DATEADD(DAY, -2, SYSDATETIME()), NULL),
 ('R-0003', N'Polea alta con cable gastado', N'El cable muestra hilos sueltos; no usar hasta revisión.', N'Sala de pesas', N'Polea alta', 'alta', 'abierto', 2, NULL, DATEADD(HOUR, -3, SYSDATETIME()), NULL);

INSERT INTO notificaciones (administrador_id, tipo_evento, tabla_origen, registro_origen_id, mensaje, fecha_hora, leida) VALUES
 (1, 'tercera_entrada', 'asistencias_usuarios', 3, N'Carla Mendoza Rojas registró su 3.ª entrada del día.', DATEADD(HOUR, 19, CAST(@ayer AS DATETIME2(0))), 1),
 (1, 'reporte_creado',  'reportes_mantenimiento', 3, N'Nuevo reporte R-0003: Polea alta con cable gastado (prioridad alta).', DATEADD(HOUR, -3, SYSDATETIME()), 0),
 (2, 'reporte_creado',  'reportes_mantenimiento', 3, N'Nuevo reporte R-0003: Polea alta con cable gastado (prioridad alta).', DATEADD(HOUR, -3, SYSDATETIME()), 0),
 (1, 'jornada_abierta', 'jornadas_personal', 4, N'Andrés Rocha Salinas inició su jornada.', DATEADD(MINUTE, 5, @base), 0);
GO

PRINT N'villagym_db creada correctamente con 13 tablas y datos de ejemplo.';
GO
