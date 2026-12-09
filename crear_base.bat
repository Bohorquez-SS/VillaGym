@echo off
REM ==================================================================
REM  VillaGym - Crea la base villagym_db DESDE CERO y aplica migraciones
REM  ATENCION: borra villagym_db si ya existe (solo esa base).
REM  Servidor: variable VILLAGYM_SQL (por defecto localhost)
REM ==================================================================
chcp 65001 >nul
setlocal
if "%VILLAGYM_SQL%"=="" set VILLAGYM_SQL=localhost
set DB_DIR=%~dp0database

echo.
echo Se va a BORRAR y crear de nuevo la base villagym_db en %VILLAGYM_SQL%.
echo (No toca ninguna otra base de datos.)
set /p RESP=Escribe SI para continuar:
if /i not "%RESP%"=="SI" (
    echo Cancelado.
    exit /b 1
)

echo.
echo [1/2] Creando villagym_db con datos de ejemplo...
sqlcmd -S %VILLAGYM_SQL% -E -C -b -f 65001 -i "%DB_DIR%\01_villagym_db.sql"
if errorlevel 1 goto error

echo.
echo [2/2] Aplicando migraciones...
call "%~dp0aplicar_migraciones.bat" nopausa
if errorlevel 1 goto error

echo.
echo Base villagym_db lista. Cuentas: admin / Admin123*   recepcion / Recepcion123*  -  App: socio U-0001 / Socio123*   instructor andres / Coach123*
if not "%1"=="nopausa" pause
exit /b 0

:error
echo.
echo ERROR al crear la base. Revisa el mensaje de arriba.
if not "%1"=="nopausa" pause
exit /b 1
