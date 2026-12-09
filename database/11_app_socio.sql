/* =====================================================================
   villagym_db - APP DEL SOCIO E INSTRUCTORES   (migración)
   Ejecutar después de 10_plan_siempre_uno.sql. Se puede ejecutar varias
   veces: solo crea lo que falta y no duplica datos.

   - configuracion: parámetros del sistema (p. ej. dias_gracia = 5).
   - cuentas_socio: acceso del socio a la app (código U-0001 + contraseña).
     La activa recepción desde la web.
   - cuentas_instructor: acceso de un coach (registro de personal).
   - sesiones_socio / sesiones_instructor: refresh tokens (solo el hash).
   - mediciones_socio: peso, talla, % grasa y medidas; el IMC es una
     columna calculada. origen = 'instructor' (oficial) o 'socio'.
   - ejercicios, rutinas, rutina_ejercicios, rutinas_completadas.
   - metas_socio: objetivos opcionales del socio.
   - No modifica ninguna tabla existente.
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------
   1. Configuración del sistema
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.configuracion', N'U') IS NULL
BEGIN
    CREATE TABLE configuracion (
        clave             VARCHAR(50)   NOT NULL,
        valor             NVARCHAR(200) NOT NULL,
        descripcion       NVARCHAR(200) NULL,
        fecha_cambio      DATETIME2(0)  NOT NULL CONSTRAINT df_config_fecha DEFAULT (SYSDATETIME()),
        cambiado_por      INT           NULL,
        CONSTRAINT pk_configuracion PRIMARY KEY (clave),
        CONSTRAINT fk_config_admin  FOREIGN KEY (cambiado_por) REFERENCES administradores(id)
    );
END
GO

IF NOT EXISTS (SELECT 1 FROM configuracion WHERE clave = 'dias_gracia')
    INSERT INTO configuracion (clave, valor, descripcion)
    VALUES ('dias_gracia', N'5', N'Días que la app del socio sigue completa después de vencer la mensualidad');
IF NOT EXISTS (SELECT 1 FROM configuracion WHERE clave = 'whatsapp_gimnasio')
    INSERT INTO configuracion (clave, valor, descripcion)
    VALUES ('whatsapp_gimnasio', N'59170000000', N'Número de WhatsApp de recepción para que el socio pida renovar');
GO

/* ---------------------------------------------------------------------
   2. Cuentas de acceso a la app
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.cuentas_socio', N'U') IS NULL
BEGIN
    CREATE TABLE cuentas_socio (
        id                INT IDENTITY(1,1) NOT NULL,
        usuario_id        INT            NOT NULL,
        hash_contrasena   NVARCHAR(200)  NOT NULL,
        activo            BIT            NOT NULL CONSTRAINT df_csocio_activo DEFAULT (1),
        debe_cambiar      BIT            NOT NULL CONSTRAINT df_csocio_cambiar DEFAULT (1),  -- contraseña temporal
        intentos_fallidos TINYINT        NOT NULL CONSTRAINT df_csocio_intentos DEFAULT (0),
        bloqueado_hasta   DATETIME2(0)   NULL,
        ultimo_acceso     DATETIME2(0)   NULL,
        fecha_creacion    DATETIME2(0)   NOT NULL CONSTRAINT df_csocio_fecha DEFAULT (SYSDATETIME()),
        creada_por        INT            NULL,
        CONSTRAINT pk_cuentas_socio    PRIMARY KEY (id),
        CONSTRAINT uq_csocio_usuario   UNIQUE (usuario_id),
        CONSTRAINT chk_csocio_intentos CHECK (intentos_fallidos <= 50),
        CONSTRAINT fk_csocio_usuario   FOREIGN KEY (usuario_id) REFERENCES usuarios(id),
        CONSTRAINT fk_csocio_admin     FOREIGN KEY (creada_por) REFERENCES administradores(id)
    );
END
GO

IF OBJECT_ID(N'dbo.cuentas_instructor', N'U') IS NULL
BEGIN
    CREATE TABLE cuentas_instructor (
        id                INT IDENTITY(1,1) NOT NULL,
        personal_id       INT            NOT NULL,
        usuario           NVARCHAR(50)   NOT NULL,
        hash_contrasena   NVARCHAR(200)  NOT NULL,
        activo            BIT            NOT NULL CONSTRAINT df_cinst_activo DEFAULT (1),
        intentos_fallidos TINYINT        NOT NULL CONSTRAINT df_cinst_intentos DEFAULT (0),
        bloqueado_hasta   DATETIME2(0)   NULL,
        ultimo_acceso     DATETIME2(0)   NULL,
        fecha_creacion    DATETIME2(0)   NOT NULL CONSTRAINT df_cinst_fecha DEFAULT (SYSDATETIME()),
        creada_por        INT            NULL,
        CONSTRAINT pk_cuentas_instructor PRIMARY KEY (id),
        CONSTRAINT uq_cinst_personal     UNIQUE (personal_id),
        CONSTRAINT uq_cinst_usuario      UNIQUE (usuario),
        CONSTRAINT chk_cinst_usuario     CHECK (LEN(usuario) >= 3),
        CONSTRAINT chk_cinst_intentos    CHECK (intentos_fallidos <= 50),
        CONSTRAINT fk_cinst_personal     FOREIGN KEY (personal_id) REFERENCES personal(id),
        CONSTRAINT fk_cinst_admin        FOREIGN KEY (creada_por) REFERENCES administradores(id)
    );
END
GO

/* ---------------------------------------------------------------------
   3. Sesiones (refresh tokens; solo el hash SHA-256)
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.sesiones_socio', N'U') IS NULL
BEGIN
    CREATE TABLE sesiones_socio (
        id                INT IDENTITY(1,1) NOT NULL,
        cuenta_id         INT           NOT NULL,
        token_hash        CHAR(64)      NOT NULL,
        fecha_creacion    DATETIME2(0)  NOT NULL CONSTRAINT df_ssocio_fecha DEFAULT (SYSDATETIME()),
        fecha_expiracion  DATETIME2(0)  NOT NULL,
        fecha_revocacion  DATETIME2(0)  NULL,
        dispositivo       NVARCHAR(150) NULL,
        CONSTRAINT pk_sesiones_socio      PRIMARY KEY (id),
        CONSTRAINT uq_ssocio_token        UNIQUE (token_hash),
        CONSTRAINT chk_ssocio_expiracion  CHECK (fecha_expiracion > fecha_creacion),
        CONSTRAINT chk_ssocio_revocacion  CHECK (fecha_revocacion IS NULL OR fecha_revocacion >= fecha_creacion),
        CONSTRAINT fk_ssocio_cuenta       FOREIGN KEY (cuenta_id) REFERENCES cuentas_socio(id)
    );
    CREATE INDEX ix_sesiones_socio ON sesiones_socio(cuenta_id) WHERE fecha_revocacion IS NULL;
END
GO

IF OBJECT_ID(N'dbo.sesiones_instructor', N'U') IS NULL
BEGIN
    CREATE TABLE sesiones_instructor (
        id                INT IDENTITY(1,1) NOT NULL,
        cuenta_id         INT           NOT NULL,
        token_hash        CHAR(64)      NOT NULL,
        fecha_creacion    DATETIME2(0)  NOT NULL CONSTRAINT df_sinst_fecha DEFAULT (SYSDATETIME()),
        fecha_expiracion  DATETIME2(0)  NOT NULL,
        fecha_revocacion  DATETIME2(0)  NULL,
        dispositivo       NVARCHAR(150) NULL,
        CONSTRAINT pk_sesiones_instructor PRIMARY KEY (id),
        CONSTRAINT uq_sinst_token         UNIQUE (token_hash),
        CONSTRAINT chk_sinst_expiracion   CHECK (fecha_expiracion > fecha_creacion),
        CONSTRAINT chk_sinst_revocacion   CHECK (fecha_revocacion IS NULL OR fecha_revocacion >= fecha_creacion),
        CONSTRAINT fk_sinst_cuenta        FOREIGN KEY (cuenta_id) REFERENCES cuentas_instructor(id)
    );
    CREATE INDEX ix_sesiones_instructor ON sesiones_instructor(cuenta_id) WHERE fecha_revocacion IS NULL;
END
GO

/* ---------------------------------------------------------------------
   4. Mediciones del socio (IMC calculado por la base)
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.mediciones_socio', N'U') IS NULL
BEGIN
    CREATE TABLE mediciones_socio (
        id              INT IDENTITY(1,1) NOT NULL,
        usuario_id      INT           NOT NULL,
        fecha           DATE          NOT NULL CONSTRAINT df_medicion_fecha DEFAULT (CAST(SYSDATETIME() AS DATE)),
        peso_kg         DECIMAL(5,1)  NOT NULL,
        talla_cm        DECIMAL(4,1)  NULL,
        grasa_pct       DECIMAL(4,1)  NULL,
        pecho_cm        DECIMAL(4,1)  NULL,
        cintura_cm      DECIMAL(4,1)  NULL,
        cadera_cm       DECIMAL(4,1)  NULL,
        brazo_cm        DECIMAL(4,1)  NULL,
        pierna_cm       DECIMAL(4,1)  NULL,
        nota            NVARCHAR(300) NULL,
        origen          VARCHAR(12)   NOT NULL CONSTRAINT df_medicion_origen DEFAULT ('socio'),
        personal_id     INT           NULL,            -- instructor que midió (si es oficial)
        fecha_registro  DATETIME2(0)  NOT NULL CONSTRAINT df_medicion_registro DEFAULT (SYSDATETIME()),
        imc AS CAST(CASE WHEN talla_cm IS NULL OR talla_cm = 0 THEN NULL
                         ELSE peso_kg / ((talla_cm / 100.0) * (talla_cm / 100.0)) END AS DECIMAL(5,2)) PERSISTED,
        CONSTRAINT pk_mediciones_socio  PRIMARY KEY (id),
        CONSTRAINT chk_medicion_peso    CHECK (peso_kg BETWEEN 20 AND 350),
        CONSTRAINT chk_medicion_talla   CHECK (talla_cm IS NULL OR talla_cm BETWEEN 100 AND 250),
        CONSTRAINT chk_medicion_grasa   CHECK (grasa_pct IS NULL OR grasa_pct BETWEEN 2 AND 70),
        CONSTRAINT chk_medicion_medidas CHECK (
            (pecho_cm   IS NULL OR pecho_cm   BETWEEN 40 AND 250) AND
            (cintura_cm IS NULL OR cintura_cm BETWEEN 40 AND 250) AND
            (cadera_cm  IS NULL OR cadera_cm  BETWEEN 40 AND 250) AND
            (brazo_cm   IS NULL OR brazo_cm   BETWEEN 10 AND 80)  AND
            (pierna_cm  IS NULL OR pierna_cm  BETWEEN 20 AND 120)),
        CONSTRAINT chk_medicion_origen  CHECK (origen IN ('socio', 'instructor')),
        CONSTRAINT chk_medicion_oficial CHECK (origen = 'socio' OR personal_id IS NOT NULL),
        CONSTRAINT fk_medicion_usuario  FOREIGN KEY (usuario_id)  REFERENCES usuarios(id),
        CONSTRAINT fk_medicion_personal FOREIGN KEY (personal_id) REFERENCES personal(id)
    );
    CREATE INDEX ix_mediciones_usuario ON mediciones_socio(usuario_id, fecha DESC);
END
GO

/* ---------------------------------------------------------------------
   5. Catálogo de ejercicios y rutinas
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.ejercicios', N'U') IS NULL
BEGIN
    CREATE TABLE ejercicios (
        id              INT IDENTITY(1,1) NOT NULL,
        nombre          NVARCHAR(100) NOT NULL,
        grupo_muscular  NVARCHAR(40)  NOT NULL,
        descripcion     NVARCHAR(300) NULL,
        activo          BIT           NOT NULL CONSTRAINT df_ejercicio_activo DEFAULT (1),
        CONSTRAINT pk_ejercicios      PRIMARY KEY (id),
        CONSTRAINT uq_ejercicio_nombre UNIQUE (nombre)
    );
END
GO

IF OBJECT_ID(N'dbo.rutinas', N'U') IS NULL
BEGIN
    CREATE TABLE rutinas (
        id              INT IDENTITY(1,1) NOT NULL,
        usuario_id      INT           NOT NULL,
        personal_id     INT           NOT NULL,         -- instructor que la asignó
        nombre          NVARCHAR(100) NOT NULL,
        objetivo        NVARCHAR(40)  NOT NULL,         -- hipertrofia, fuerza, pérdida de grasa...
        indicaciones    NVARCHAR(500) NULL,
        dias            TINYINT       NOT NULL,         -- cantidad de días de la rutina (Día 1..N)
        activa          BIT           NOT NULL CONSTRAINT df_rutina_activa DEFAULT (1),
        fecha_creacion  DATETIME2(0)  NOT NULL CONSTRAINT df_rutina_fecha DEFAULT (SYSDATETIME()),
        CONSTRAINT pk_rutinas         PRIMARY KEY (id),
        CONSTRAINT chk_rutina_dias    CHECK (dias BETWEEN 1 AND 7),
        CONSTRAINT fk_rutina_usuario  FOREIGN KEY (usuario_id)  REFERENCES usuarios(id),
        CONSTRAINT fk_rutina_personal FOREIGN KEY (personal_id) REFERENCES personal(id)
    );
    -- Un socio tiene a lo sumo una rutina activa
    CREATE UNIQUE INDEX uq_rutina_activa ON rutinas(usuario_id) WHERE activa = 1;
END
GO

IF OBJECT_ID(N'dbo.rutina_ejercicios', N'U') IS NULL
BEGIN
    CREATE TABLE rutina_ejercicios (
        id              INT IDENTITY(1,1) NOT NULL,
        rutina_id       INT           NOT NULL,
        dia             TINYINT       NOT NULL,
        orden           TINYINT       NOT NULL,
        ejercicio_id    INT           NOT NULL,
        series          TINYINT       NOT NULL,
        repeticiones    NVARCHAR(20)  NOT NULL,          -- «12», «8-10», «30 s»
        peso_kg         DECIMAL(5,1)  NULL,
        descanso_seg    SMALLINT      NULL,
        nota            NVARCHAR(200) NULL,
        CONSTRAINT pk_rutina_ejercicios PRIMARY KEY (id),
        CONSTRAINT uq_rutina_dia_orden  UNIQUE (rutina_id, dia, orden),
        CONSTRAINT chk_rejercicio_dia   CHECK (dia BETWEEN 1 AND 7),
        CONSTRAINT chk_rejercicio_series CHECK (series BETWEEN 1 AND 20),
        CONSTRAINT chk_rejercicio_peso  CHECK (peso_kg IS NULL OR peso_kg BETWEEN 0 AND 500),
        CONSTRAINT chk_rejercicio_desc  CHECK (descanso_seg IS NULL OR descanso_seg BETWEEN 0 AND 900),
        CONSTRAINT fk_rejercicio_rutina FOREIGN KEY (rutina_id)    REFERENCES rutinas(id) ON DELETE CASCADE,
        CONSTRAINT fk_rejercicio_ej     FOREIGN KEY (ejercicio_id) REFERENCES ejercicios(id)
    );
END
GO

IF OBJECT_ID(N'dbo.rutinas_completadas', N'U') IS NULL
BEGIN
    CREATE TABLE rutinas_completadas (
        id              INT IDENTITY(1,1) NOT NULL,
        rutina_id       INT           NOT NULL,
        dia             TINYINT       NOT NULL,
        fecha           DATE          NOT NULL CONSTRAINT df_rcompletada_fecha DEFAULT (CAST(SYSDATETIME() AS DATE)),
        sensacion       TINYINT       NULL,              -- 1 (muy difícil) a 5 (muy fácil)
        fecha_registro  DATETIME2(0)  NOT NULL CONSTRAINT df_rcompletada_registro DEFAULT (SYSDATETIME()),
        CONSTRAINT pk_rutinas_completadas PRIMARY KEY (id),
        CONSTRAINT uq_rcompletada         UNIQUE (rutina_id, dia, fecha),
        CONSTRAINT chk_rcompletada_dia    CHECK (dia BETWEEN 1 AND 7),
        CONSTRAINT chk_rcompletada_sens   CHECK (sensacion IS NULL OR sensacion BETWEEN 1 AND 5),
        CONSTRAINT fk_rcompletada_rutina  FOREIGN KEY (rutina_id) REFERENCES rutinas(id)
    );
END
GO

/* ---------------------------------------------------------------------
   6. Metas del socio
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.metas_socio', N'U') IS NULL
BEGIN
    CREATE TABLE metas_socio (
        id              INT IDENTITY(1,1) NOT NULL,
        usuario_id      INT           NOT NULL,
        tipo            VARCHAR(12)   NOT NULL,          -- peso, grasa, cintura, asistencia
        valor_inicial   DECIMAL(6,1)  NOT NULL,
        valor_objetivo  DECIMAL(6,1)  NOT NULL,
        fecha_limite    DATE          NULL,
        estado          VARCHAR(12)   NOT NULL CONSTRAINT df_meta_estado DEFAULT ('activa'),
        fecha_creacion  DATETIME2(0)  NOT NULL CONSTRAINT df_meta_fecha DEFAULT (SYSDATETIME()),
        CONSTRAINT pk_metas_socio    PRIMARY KEY (id),
        CONSTRAINT chk_meta_tipo     CHECK (tipo IN ('peso', 'grasa', 'cintura', 'asistencia')),
        CONSTRAINT chk_meta_estado   CHECK (estado IN ('activa', 'cumplida', 'cancelada')),
        CONSTRAINT chk_meta_valores  CHECK (valor_inicial <> valor_objetivo),
        CONSTRAINT fk_meta_usuario   FOREIGN KEY (usuario_id) REFERENCES usuarios(id)
    );
    CREATE UNIQUE INDEX uq_meta_activa ON metas_socio(usuario_id, tipo) WHERE estado = 'activa';
END
GO

/* ---------------------------------------------------------------------
   7. Catálogo base de ejercicios (solo los que falten)
   --------------------------------------------------------------------- */
DECLARE @ej TABLE (nombre NVARCHAR(100), grupo NVARCHAR(40), descripcion NVARCHAR(300));
INSERT INTO @ej VALUES
 (N'Sentadilla con barra',      N'Piernas',  N'Barra sobre trapecios, bajar hasta muslos paralelos al piso.'),
 (N'Prensa de piernas',         N'Piernas',  N'Pies al ancho de hombros, no bloquear rodillas arriba.'),
 (N'Peso muerto rumano',        N'Piernas',  N'Cadera atrás, espalda neutra, barra pegada a las piernas.'),
 (N'Zancadas con mancuernas',   N'Piernas',  N'Paso largo, rodilla trasera cerca del piso.'),
 (N'Elevación de talones',      N'Piernas',  N'Pantorrillas; pausa de un segundo arriba.'),
 (N'Press de banca',            N'Pecho',    N'Escápulas juntas, barra a la altura del pecho medio.'),
 (N'Press inclinado con mancuernas', N'Pecho', N'Banco a 30°, codos a 45° del torso.'),
 (N'Aperturas en máquina',      N'Pecho',    N'Movimiento controlado, sin rebotar.'),
 (N'Flexiones de pecho',        N'Pecho',    N'Cuerpo recto, pecho cerca del piso.'),
 (N'Dominadas asistidas',       N'Espalda',  N'Agarre prono, llevar el pecho a la barra.'),
 (N'Jalón al pecho',            N'Espalda',  N'Llevar la barra a la clavícula, sin balanceo.'),
 (N'Remo con barra',            N'Espalda',  N'Torso inclinado, tirar hacia el ombligo.'),
 (N'Remo en polea baja',        N'Espalda',  N'Espalda recta, juntar escápulas al final.'),
 (N'Press militar',             N'Hombros',  N'De pie, abdomen firme, barra sobre la cabeza.'),
 (N'Elevaciones laterales',     N'Hombros',  N'Codos levemente flexionados hasta la altura del hombro.'),
 (N'Curl de bíceps con barra',  N'Brazos',   N'Codos fijos al costado.'),
 (N'Curl martillo',             N'Brazos',   N'Agarre neutro, alternado.'),
 (N'Extensión de tríceps en polea', N'Brazos', N'Codos pegados, extensión completa.'),
 (N'Fondos en paralelas',       N'Brazos',   N'Torso vertical para enfocar tríceps.'),
 (N'Plancha abdominal',         N'Core',     N'Cuerpo alineado, sostener el tiempo indicado.'),
 (N'Crunch en máquina',         N'Core',     N'Exhalar al contraer.'),
 (N'Elevación de piernas',      N'Core',     N'Colgado o en banco, sin balanceo.'),
 (N'Caminadora',                N'Cardio',   N'Ritmo moderado o intervalos según indicación.'),
 (N'Bicicleta estática',        N'Cardio',   N'Cadencia constante.'),
 (N'Remo ergómetro',            N'Cardio',   N'Piernas, tronco y brazos en ese orden.'),
 (N'Burpees',                   N'Funcional', N'Sentadilla, plancha, flexión y salto.'),
 (N'Kettlebell swing',          N'Funcional', N'Impulso de cadera, brazos relajados.');

INSERT INTO ejercicios (nombre, grupo_muscular, descripcion)
SELECT e.nombre, e.grupo, e.descripcion
FROM @ej e
WHERE NOT EXISTS (SELECT 1 FROM ejercicios x WHERE x.nombre = e.nombre);
GO

/* ---------------------------------------------------------------------
   8. Datos de prueba (ficticios; solo en socios y personal con correo .test
      o sin correo de los scripts de ejemplo, y solo si faltan)
      Socios:      U-0001, U-0007, U-0009, U-0012  /  contraseña Socio123*
      Instructor:  andres (P-001)                   /  contraseña Coach123*
   --------------------------------------------------------------------- */
DECLARE @hashSocio NVARCHAR(200) = N'AQAAAAIAAYagAAAAED/NCs2CG1HXhtBxD/99ZPoyq4qxHUXXqWUaI6Su50xc5YVCiqU2VfYn7Lnkbu6soA==';
DECLARE @hashCoach NVARCHAR(200) = N'AQAAAAIAAYagAAAAEAROBbTs8iZDTtovZz5rFs/YXYLnHPWQarqFEqvYw9lxKoKEodLQRlSE+MsfdDAa9Q==';
DECLARE @admin INT = (SELECT TOP 1 id FROM administradores WHERE usuario = N'admin');

-- U-0001 Carla (al día), U-0007 Valeria (venció ayer: en gracia),
-- U-0009 Camila (venció hace 12 días: modo restringido), U-0012 Ana Lucía (vence en 3 días)
INSERT INTO cuentas_socio (usuario_id, hash_contrasena, debe_cambiar, creada_por)
SELECT u.id, @hashSocio, 0, @admin
FROM usuarios u
WHERE u.codigo IN ('U-0001', 'U-0007', 'U-0009', 'U-0012')
  AND (u.email IS NULL OR u.email LIKE N'%.test')
  AND NOT EXISTS (SELECT 1 FROM cuentas_socio c WHERE c.usuario_id = u.id);

INSERT INTO cuentas_instructor (personal_id, usuario, hash_contrasena, creada_por)
SELECT p.id, N'andres', @hashCoach, @admin
FROM personal p
WHERE p.codigo = 'P-001' AND p.email LIKE N'%.test'
  AND NOT EXISTS (SELECT 1 FROM cuentas_instructor c WHERE c.personal_id = p.id)
  AND NOT EXISTS (SELECT 1 FROM cuentas_instructor c WHERE c.usuario = N'andres');

DECLARE @coach INT = (SELECT id FROM personal WHERE codigo = 'P-001');
DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);

-- Mediciones de Carla (U-0001): progreso de 4 meses
DECLARE @carla INT = (SELECT id FROM usuarios WHERE codigo = 'U-0001' AND (email IS NULL OR email LIKE N'%.test'));
IF @carla IS NOT NULL AND @coach IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM mediciones_socio WHERE usuario_id = @carla)
BEGIN
    INSERT INTO mediciones_socio (usuario_id, fecha, peso_kg, talla_cm, grasa_pct, pecho_cm, cintura_cm, cadera_cm, brazo_cm, pierna_cm, origen, personal_id, nota) VALUES
     (@carla, DATEADD(DAY, -120, @hoy), 68.4, 163, 31.5, 94, 82, 104, 29.5, 58, 'instructor', @coach, N'Evaluación inicial'),
     (@carla, DATEADD(DAY, -90,  @hoy), 67.1, 163, 30.2, 93, 80, 103, 29.5, 57.5, 'instructor', @coach, NULL),
     (@carla, DATEADD(DAY, -60,  @hoy), 66.0, 163, 29.0, 92, 78.5, 102, 29.8, 57, 'instructor', @coach, N'Buena adherencia'),
     (@carla, DATEADD(DAY, -45,  @hoy), 65.8, NULL, NULL, NULL, NULL, NULL, NULL, NULL, 'socio', NULL, N'Me pesé en casa'),
     (@carla, DATEADD(DAY, -30,  @hoy), 65.1, 163, 27.9, 91.5, 77, 101, 30.2, 56.5, 'instructor', @coach, NULL),
     (@carla, DATEADD(DAY, -7,   @hoy), 64.3, 163, 27.1, 91, 76, 100, 30.5, 56, 'instructor', @coach, N'Subir carga en piernas');
END

-- Rutina activa de Carla (3 días)
IF @carla IS NOT NULL AND @coach IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM rutinas WHERE usuario_id = @carla)
BEGIN
    INSERT INTO rutinas (usuario_id, personal_id, nombre, objetivo, indicaciones, dias, fecha_creacion)
    VALUES (@carla, @coach, N'Tonificación 3 días', N'Pérdida de grasa',
            N'Calentar 10 min en caminadora antes de empezar. Hidratarse entre series.', 3,
            DATEADD(DAY, -30, CAST(@hoy AS DATETIME2(0))));
    DECLARE @rutina INT = SCOPE_IDENTITY();

    INSERT INTO rutina_ejercicios (rutina_id, dia, orden, ejercicio_id, series, repeticiones, peso_kg, descanso_seg, nota)
    SELECT @rutina, r.dia, r.orden, e.id, r.series, r.reps, r.peso, r.descanso, r.nota
    FROM (VALUES
        (1, 1, N'Sentadilla con barra',     4, N'12',    30.0, 90,  NULL),
        (1, 2, N'Prensa de piernas',        3, N'15',    80.0, 75,  NULL),
        (1, 3, N'Zancadas con mancuernas',  3, N'10',     8.0, 60,  N'10 por pierna'),
        (1, 4, N'Elevación de talones',     4, N'20',    NULL, 45,  NULL),
        (1, 5, N'Plancha abdominal',        3, N'40 s',  NULL, 30,  NULL),
        (2, 1, N'Press inclinado con mancuernas', 4, N'10', 10.0, 90, NULL),
        (2, 2, N'Jalón al pecho',           4, N'12',    35.0, 75,  NULL),
        (2, 3, N'Remo en polea baja',       3, N'12',    30.0, 75,  NULL),
        (2, 4, N'Elevaciones laterales',    3, N'15',     4.0, 45,  NULL),
        (2, 5, N'Extensión de tríceps en polea', 3, N'12', 15.0, 45, NULL),
        (3, 1, N'Peso muerto rumano',       4, N'10',    35.0, 90,  N'Espalda neutra'),
        (3, 2, N'Kettlebell swing',         4, N'15',    12.0, 60,  NULL),
        (3, 3, N'Burpees',                  3, N'10',    NULL, 60,  NULL),
        (3, 4, N'Bicicleta estática',       1, N'15 min', NULL, NULL, N'Intervalos 1 min rápido / 1 min suave')
    ) AS r(dia, orden, ejercicio, series, reps, peso, descanso, nota)
    JOIN ejercicios e ON e.nombre = r.ejercicio;

    INSERT INTO rutinas_completadas (rutina_id, dia, fecha, sensacion) VALUES
     (@rutina, 1, DATEADD(DAY, -6, @hoy), 3),
     (@rutina, 2, DATEADD(DAY, -5, @hoy), 4),
     (@rutina, 3, DATEADD(DAY, -3, @hoy), 2),
     (@rutina, 1, DATEADD(DAY, -2, @hoy), 3);

    INSERT INTO metas_socio (usuario_id, tipo, valor_inicial, valor_objetivo, fecha_limite)
    VALUES (@carla, 'peso', 68.4, 62.0, DATEADD(MONTH, 2, @hoy));
END

-- Camila (U-0009, modo restringido) también tiene rutina y mediciones,
-- para comprobar que la app las oculta cuando vence la gracia.
DECLARE @camila INT = (SELECT id FROM usuarios WHERE codigo = 'U-0009' AND (email IS NULL OR email LIKE N'%.test'));
IF @camila IS NOT NULL AND @coach IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM rutinas WHERE usuario_id = @camila)
BEGIN
    INSERT INTO mediciones_socio (usuario_id, fecha, peso_kg, talla_cm, grasa_pct, cintura_cm, origen, personal_id) VALUES
     (@camila, DATEADD(DAY, -40, @hoy), 58.2, 158, 26.0, 72, 'instructor', @coach),
     (@camila, DATEADD(DAY, -15, @hoy), 57.6, 158, 25.4, 71, 'instructor', @coach);

    INSERT INTO rutinas (usuario_id, personal_id, nombre, objetivo, dias, fecha_creacion)
    VALUES (@camila, @coach, N'Fuerza básica', N'Fuerza', 2, DATEADD(DAY, -40, CAST(@hoy AS DATETIME2(0))));
    DECLARE @rutina2 INT = SCOPE_IDENTITY();

    INSERT INTO rutina_ejercicios (rutina_id, dia, orden, ejercicio_id, series, repeticiones, peso_kg, descanso_seg)
    SELECT @rutina2, r.dia, r.orden, e.id, r.series, r.reps, r.peso, r.descanso
    FROM (VALUES
        (1, 1, N'Sentadilla con barra', 5, N'5', 40.0, 120),
        (1, 2, N'Press de banca',       5, N'5', 25.0, 120),
        (2, 1, N'Peso muerto rumano',   5, N'5', 40.0, 120),
        (2, 2, N'Press militar',        5, N'5', 15.0, 120)
    ) AS r(dia, orden, ejercicio, series, reps, peso, descanso)
    JOIN ejercicios e ON e.nombre = r.ejercicio;
END
GO

PRINT N'App del socio lista (configuracion, cuentas, sesiones, mediciones, rutinas y metas).';
GO
