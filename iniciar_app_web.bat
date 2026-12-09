@echo off
REM ==================================================================
REM  VillaGym - Sirve la app web (Flutter) en http://localhost:8090
REM  Requiere la API corriendo (iniciar_api.bat), Flutter y Python 3.
REM  Compila la primera vez; para recompilar: iniciar_app_web.bat compilar
REM  El servidor devuelve index.html en las rutas de la app (/login,
REM  /socio, /coach, ...): un servidor estatico comun da 404 al recargar.
REM ==================================================================
chcp 65001 >nul
cd /d "%~dp0app"

if /i "%~1"=="compilar" goto compilar
if exist "build\web\index.html" goto servir

:compilar
echo Compilando la app web (tarda alrededor de un minuto)...
call flutter build web --release
if errorlevel 1 (
    echo No se pudo compilar la app web.
    pause
    exit /b 1
)

:servir
echo.
echo App web de VillaGym en http://localhost:8090  (Ctrl+C para detenerla)
start "" http://localhost:8090
python servir_web.py 8090
pause
