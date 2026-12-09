@echo off
REM ==================================================================
REM  VillaGym - Aplica las migraciones 04 en adelante sobre villagym_db
REM  No borra datos. Se puede ejecutar las veces que quieras.
REM  Cada script nuevo (11_..., 12_...) se agrega a la lista de abajo.
REM ==================================================================
chcp 65001 >nul
setlocal
if "%VILLAGYM_SQL%"=="" set VILLAGYM_SQL=localhost
set DB_DIR=%~dp0database

for %%F in (
    04_mensualidades.sql
    05_finanzas.sql
    06_anulaciones.sql
    07_roles_y_seguridad.sql
    08_planes.sql
    09_sesiones_refresh.sql
    10_plan_siempre_uno.sql
    11_app_socio.sql
    12_opinion_socios.sql
) do (
    echo   - %%F
    sqlcmd -S %VILLAGYM_SQL% -E -C -b -f 65001 -i "%DB_DIR%\%%F"
    if errorlevel 1 goto error
)

echo.
echo Migraciones aplicadas.
if not "%1"=="nopausa" pause
exit /b 0

:error
echo.
echo ERROR al aplicar las migraciones. Revisa el mensaje de arriba.
if not "%1"=="nopausa" pause
exit /b 1
