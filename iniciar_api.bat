@echo off
REM ==================================================================
REM  VillaGym - Arranca la API en http://localhost:5080
REM  Swagger (documentación y pruebas): http://localhost:5080/swagger
REM  Requiere la base villagym_db (crear_base.bat) y el SDK de .NET 10.
REM ==================================================================
chcp 65001 >nul
cd /d "%~dp0api\VillaGym.Api"
echo Iniciando la API de VillaGym en http://localhost:5080 ...
echo (Ctrl+C para detenerla)
dotnet run --launch-profile http
pause
