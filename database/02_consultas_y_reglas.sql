/* =====================================================================
   villagym_db - Consultas del administrador y pruebas de las reglas
   Ejecutar DESPUÉS de 01_villagym_db.sql.
   Las pruebas van dentro de una transacción que se revierte al final,
   así que no modifican los datos de ejemplo.
   ===================================================================== */
USE villagym_db;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ---------------------------------------------------------------------
   A. CONSULTAS DEL ADMINISTRADOR
   --------------------------------------------------------------------- */

-- A1. Entradas de hoy
SELECT a.fecha_hora_entrada, u.codigo, u.nombres + N' ' + u.apellidos AS usuario,
       a.numero_entrada, ad.nombre_completo AS registrado_por
FROM asistencias_usuarios a
JOIN usuarios u         ON u.id  = a.usuario_id
JOIN administradores ad ON ad.id = a.registrado_por
WHERE a.fecha = CAST(SYSDATETIME() AS DATE)
ORDER BY a.fecha_hora_entrada;

-- A2. ¿Quién está trabajando ahora? (jornadas abiertas)
SELECT p.codigo, p.nombres + N' ' + p.apellidos AS empleado, c.nombre AS categoria,
       j.fecha_hora_entrada,
       DATEDIFF(MINUTE, j.fecha_hora_entrada, SYSDATETIME()) AS minutos_trabajados
FROM jornadas_personal j
JOIN personal p             ON p.id = j.personal_id
JOIN categorias_personal c  ON c.id = p.categoria_id
WHERE j.fecha_hora_salida IS NULL;

-- A3. Promedio de evaluación por empleado
SELECT p.codigo, p.nombres + N' ' + p.apellidos AS empleado,
       COUNT(*) AS evaluaciones,
       CAST(AVG(CAST(e.puntuacion AS DECIMAL(4,2))) AS DECIMAL(4,2)) AS promedio
FROM evaluaciones_personal e
JOIN personal p ON p.id = e.personal_id
GROUP BY p.codigo, p.nombres, p.apellidos
ORDER BY promedio DESC;

-- A4. Promedio por empleado y aspecto
SELECT p.nombres + N' ' + p.apellidos AS empleado, ae.nombre AS aspecto,
       CAST(AVG(CAST(e.puntuacion AS DECIMAL(4,2))) AS DECIMAL(4,2)) AS promedio
FROM evaluaciones_personal e
JOIN personal p             ON p.id  = e.personal_id
JOIN aspectos_evaluacion ae ON ae.id = e.aspecto_id
GROUP BY p.nombres, p.apellidos, ae.nombre
ORDER BY empleado, aspecto;

-- A5. Horas trabajadas por empleado en los últimos 7 días (jornadas cerradas)
SELECT p.nombres + N' ' + p.apellidos AS empleado,
       CAST(SUM(DATEDIFF(MINUTE, j.fecha_hora_entrada, j.fecha_hora_salida)) / 60.0 AS DECIMAL(6,2)) AS horas
FROM jornadas_personal j
JOIN personal p ON p.id = j.personal_id
WHERE j.fecha_hora_salida IS NOT NULL
  AND j.fecha_hora_entrada >= DATEADD(DAY, -7, SYSDATETIME())
GROUP BY p.nombres, p.apellidos;

-- A6. Reportes de mantenimiento pendientes
SELECT r.codigo, r.titulo, r.prioridad, r.estado, r.area,
       rp.nombres + N' ' + rp.apellidos AS reportado_por,
       ISNULL(asg.nombres + N' ' + asg.apellidos, N'(sin asignar)') AS asignado_a,
       (SELECT COUNT(*) FROM adjuntos_reporte ar WHERE ar.reporte_id = r.id) AS adjuntos
FROM reportes_mantenimiento r
JOIN personal rp       ON rp.id  = r.reportado_por
LEFT JOIN personal asg ON asg.id = r.asignado_a
WHERE r.estado <> 'cerrado'
ORDER BY CASE r.prioridad WHEN 'alta' THEN 1 WHEN 'media' THEN 2 ELSE 3 END, r.fecha_reporte;

-- A7. Notificaciones no leídas del administrador 1
SELECT fecha_hora, tipo_evento, mensaje, tabla_origen, registro_origen_id
FROM notificaciones
WHERE administrador_id = 1 AND leida = 0
ORDER BY fecha_hora DESC;

-- A8. Archivos por categoría
SELECT categoria, COUNT(*) AS cantidad, SUM(tamano_bytes) / 1024 AS total_kb
FROM archivos
GROUP BY categoria;
GO

/* ---------------------------------------------------------------------
   B. PRUEBAS DE LAS REGLAS DE NEGOCIO
   Cada prueba muestra ACEPTADO o RECHAZADO con el mensaje de SQL Server.
   --------------------------------------------------------------------- */
SET XACT_ABORT OFF;
BEGIN TRANSACTION;

DECLARE @hoy DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @ahora DATETIME2(0) = SYSDATETIME();

-- B1. 3.ª entrada de Carla (tiene 2 hoy) -> ACEPTADO
BEGIN TRY
    INSERT INTO asistencias_usuarios (usuario_id, fecha, numero_entrada, fecha_hora_entrada, registrado_por)
    VALUES (1, @hoy, 3, @ahora, 1);
    PRINT N'B1 3.ª entrada: ACEPTADO (esperado)';
END TRY
BEGIN CATCH PRINT N'B1 3.ª entrada: RECHAZADO -> ' + ERROR_MESSAGE(); END CATCH;

-- B2. 4.ª entrada de Carla -> RECHAZADO por chk_numero_entrada
BEGIN TRY
    INSERT INTO asistencias_usuarios (usuario_id, fecha, numero_entrada, fecha_hora_entrada, registrado_por)
    VALUES (1, @hoy, 4, @ahora, 1);
    PRINT N'B2 4.ª entrada: ACEPTADO (¡no debería!)';
END TRY
BEGIN CATCH PRINT N'B2 4.ª entrada: RECHAZADO (esperado) -> ' + ERROR_MESSAGE(); END CATCH;

-- B3. Repetir número de entrada del día -> RECHAZADO por uq_usuario_dia_entrada
BEGIN TRY
    INSERT INTO asistencias_usuarios (usuario_id, fecha, numero_entrada, fecha_hora_entrada, registrado_por)
    VALUES (2, @hoy, 1, @ahora, 1);
    PRINT N'B3 número repetido: ACEPTADO (¡no debería!)';
END TRY
BEGIN CATCH PRINT N'B3 número repetido: RECHAZADO (esperado) -> ' + ERROR_MESSAGE(); END CATCH;

-- B4. Segunda jornada abierta para Andrés (ya tiene una) -> RECHAZADO por uq_una_jornada_abierta
BEGIN TRY
    INSERT INTO jornadas_personal (personal_id, fecha_hora_entrada, registrado_entrada_por)
    VALUES (1, @ahora, 1);
    PRINT N'B4 segunda jornada abierta: ACEPTADO (¡no debería!)';
END TRY
BEGIN CATCH PRINT N'B4 segunda jornada abierta: RECHAZADO (esperado) -> ' + ERROR_MESSAGE(); END CATCH;

-- B5. Salida para Rubén (no tiene jornada abierta) -> 0 filas
UPDATE jornadas_personal
SET fecha_hora_salida = DATEADD(SECOND, 1, @ahora), registrado_salida_por = 1
WHERE personal_id = 3 AND fecha_hora_salida IS NULL;
PRINT N'B5 salida sin entrada abierta: filas afectadas = ' + CAST(@@ROWCOUNT AS NVARCHAR(10)) + N' (esperado 0)';

-- B6. Salida anterior a la entrada -> RECHAZADO por chk_salida_posterior
BEGIN TRY
    UPDATE jornadas_personal
    SET fecha_hora_salida = DATEADD(HOUR, -1, fecha_hora_entrada), registrado_salida_por = 1
    WHERE personal_id = 1 AND fecha_hora_salida IS NULL;
    PRINT N'B6 salida anterior: ACEPTADO (¡no debería!)';
END TRY
BEGIN CATCH PRINT N'B6 salida anterior: RECHAZADO (esperado) -> ' + ERROR_MESSAGE(); END CATCH;

-- B7. Cerrar jornada de Andrés y abrir otra nueva -> ACEPTADO
BEGIN TRY
    UPDATE jornadas_personal
    SET fecha_hora_salida = DATEADD(MINUTE, 1, @ahora), registrado_salida_por = 1
    WHERE personal_id = 1 AND fecha_hora_salida IS NULL;
    INSERT INTO jornadas_personal (personal_id, fecha_hora_entrada, registrado_entrada_por)
    VALUES (1, DATEADD(MINUTE, 2, @ahora), 1);
    PRINT N'B7 nueva jornada tras cerrar la anterior: ACEPTADO (esperado)';
END TRY
BEGIN CATCH PRINT N'B7 nueva jornada: RECHAZADO -> ' + ERROR_MESSAGE(); END CATCH;

-- B8. Puntuación 7 -> RECHAZADO por chk_puntuacion
BEGIN TRY
    INSERT INTO evaluaciones_personal (personal_id, administrador_id, aspecto_id, puntuacion, comentario)
    VALUES (1, 1, 1, 7, N'Excelente');
    PRINT N'B8 puntuación 7: ACEPTADO (¡no debería!)';
END TRY
BEGIN CATCH PRINT N'B8 puntuación 7: RECHAZADO (esperado) -> ' + ERROR_MESSAGE(); END CATCH;

-- B9. Comentario vacío -> RECHAZADO por chk_comentario
BEGIN TRY
    INSERT INTO evaluaciones_personal (personal_id, administrador_id, aspecto_id, puntuacion, comentario)
    VALUES (1, 1, 1, 4, N'   ');
    PRINT N'B9 comentario vacío: ACEPTADO (¡no debería!)';
END TRY
BEGIN CATCH PRINT N'B9 comentario vacío: RECHAZADO (esperado) -> ' + ERROR_MESSAGE(); END CATCH;

-- B10. Archivo .exe -> RECHAZADO por chk_archivo_tipo
BEGIN TRY
    INSERT INTO archivos (nombre_original, nombre_guardado, ruta_relativa, tipo_mime, tamano_bytes, categoria, subido_por)
    VALUES (N'virus.exe', 'prueba.exe', 'adjunto_reporte/prueba.exe', 'application/x-msdownload', 1000, 'adjunto_reporte', 1);
    PRINT N'B10 archivo .exe: ACEPTADO (¡no debería!)';
END TRY
BEGIN CATCH PRINT N'B10 archivo .exe: RECHAZADO (esperado) -> ' + ERROR_MESSAGE(); END CATCH;

-- B11. Archivo de 6 MB -> RECHAZADO por chk_archivo_tamano
BEGIN TRY
    INSERT INTO archivos (nombre_original, nombre_guardado, ruta_relativa, tipo_mime, tamano_bytes, categoria, subido_por)
    VALUES (N'foto.jpg', 'prueba.jpg', 'foto_usuario/prueba.jpg', 'image/jpeg', 6291456, 'foto_usuario', 1);
    PRINT N'B11 archivo 6 MB: ACEPTADO (¡no debería!)';
END TRY
BEGIN CATCH PRINT N'B11 archivo 6 MB: RECHAZADO (esperado) -> ' + ERROR_MESSAGE(); END CATCH;

-- B12. Reporte cerrado sin fecha de cierre -> RECHAZADO por chk_reporte_cierre
BEGIN TRY
    UPDATE reportes_mantenimiento SET estado = 'cerrado' WHERE codigo = 'R-0003';
    PRINT N'B12 cerrar sin fecha: ACEPTADO (¡no debería!)';
END TRY
BEGIN CATCH PRINT N'B12 cerrar sin fecha: RECHAZADO (esperado) -> ' + ERROR_MESSAGE(); END CATCH;

ROLLBACK TRANSACTION;
PRINT N'--- Pruebas terminadas; cambios revertidos. ---';
GO

-- B13. Registrar salida de un usuario -> ERROR: la columna no existe (error de compilación, se ejecuta aparte)
-- UPDATE asistencias_usuarios SET fecha_hora_salida = SYSDATETIME() WHERE id = 1;
