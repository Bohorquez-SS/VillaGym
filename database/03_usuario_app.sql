/* =====================================================================
   villagym_db - Usuario de la aplicación con permisos mínimos (opcional)
   Requiere que SQL Server tenga activada la autenticación mixta
   (SSMS > clic derecho en el servidor > Propiedades > Seguridad >
    "Modo de autenticación de SQL Server y Windows" y reiniciar el servicio).
   CAMBIA la contraseña antes de ejecutarlo.
   ===================================================================== */
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = N'villagym_app')
    CREATE LOGIN villagym_app WITH PASSWORD = N'Cambiar.Esta.Clave.2026!', CHECK_POLICY = ON;
GO
USE villagym_db;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'villagym_app')
    CREATE USER villagym_app FOR LOGIN villagym_app;
GO
-- Solo leer y escribir datos: no puede crear, borrar ni alterar tablas.
ALTER ROLE db_datareader ADD MEMBER villagym_app;
ALTER ROLE db_datawriter ADD MEMBER villagym_app;
GO
-- Cadena de conexión para appsettings.json o User Secrets:
-- Server=localhost;Database=villagym_db;User Id=villagym_app;Password=...;TrustServerCertificate=True
