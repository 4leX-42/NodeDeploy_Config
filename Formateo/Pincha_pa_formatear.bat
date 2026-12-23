@echo off
setlocal EnableExtensions EnableDelayedExpansion
REM ============================================================
REM  NodeDeploy - Formateo (portatil usado -> usuario nuevo)
REM  Carpeta aparte: basta con esta carpeta (no hace falta el resto de NodeDeploy).
REM  Acciones opcionales (una o varias): 1 borrar cuentas y perfiles de usuarios anteriores
REM  (1 = todo, 2 = elegir) y su rastro en el equipo (cache, certificados, credenciales), 2 cambiar el nombre del equipo, 3 cambiar de dominio (menu de
REM  sedes de Dominios.txt como NodeDeploy). La 1 deja un acta. Detalle: Formateo.ps1.
REM  Uso:
REM     Pincha_pa_formatear.bat                    -> menu, aplicar, verificar y reiniciar
REM     Pincha_pa_formatear.bat simular            -> solo ensena lo que encuentra
REM  Parametros extra (se pasan tal cual a Formateo.ps1), p.ej.:
REM     Pincha_pa_formatear.bat -Conservar juan.perez   (no proponer ese perfil; varios: a,b)
REM     Pincha_pa_formatear.bat -NuevoNombre AND-JuanPerez
REM     Pincha_pa_formatear.bat -Dominio 2              (sede 2 de Dominios.txt; o empresa.local / no)
REM     Pincha_pa_formatear.bat -Tecnico ana.garcia -Ticket 12345   (datos para el acta)
REM     Pincha_pa_formatear.bat -ConservarWifi Oficina  (las de Andersen ya se quedan)
REM     Pincha_pa_formatear.bat -SinReinicio            (no reiniciar al terminar)
REM  Con la sesion del Administrador local, desde el disco o su escritorio (no el de un usuario a borrar).
REM ============================================================

set "SCRIPT_DIR=%~dp0"
if "%SCRIPT_DIR:~-1%"=="\" set "SCRIPT_DIR=%SCRIPT_DIR:~0,-1%"
set "PS1=%SCRIPT_DIR%\Formateo.ps1"
set "STATE_DIR=%SCRIPT_DIR%\informes"
set "ALL_ARGS=%*"

REM ---- Primer argumento "simular" = -Simular; el resto se pasa tal cual ----
set "EXTRA="
set "SIM="
if /I "%~1"=="simular" (
    set "SIM=-Simular"
    goto :collect
)
set "EXTRA=%*"
goto :args_done
:collect
shift
if "%~1"=="" goto :args_done
set "EXTRA=!EXTRA! %1"
goto :collect
:args_done

set "NOREBOOT=0"
if defined EXTRA (
    echo !EXTRA! | findstr /i /c:"-SinReinicio" >nul && set "NOREBOOT=1"
)

echo.
echo ============================================================
echo   NodeDeploy - Formateo %SIM% %EXTRA%
echo   Equipo: %COMPUTERNAME%   Usuario: %USERNAME%
echo   Fecha: %DATE% %TIME%
echo ============================================================

REM ---- Admin (si no, relanza con UAC conservando los argumentos) ----
net session >nul 2>&1
if errorlevel 1 (
    echo [INFO] Sin privilegios de administrador. Solicitando elevacion UAC...
    if defined ALL_ARGS (
        powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%ALL_ARGS%' -Verb RunAs"
    ) else (
        powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    )
    exit /b 0
)

if not exist "%PS1%" (
    echo [FATAL] No se encontro Formateo.ps1 al lado de este .bat: !SCRIPT_DIR!
    set "RC=2"
    goto :END
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -StatePath "%STATE_DIR%" %SIM% %EXTRA%
set "RC=!ERRORLEVEL!"

echo.
echo ============================================================
if "!RC!"=="0" (
    echo   RESULT: SUCCESS   exit=0
) else if "!RC!"=="3" (
    echo   RESULT: PENDIENTE DE REINICIO   exit=3   Lo que seguia en uso se borra solo al arrancar.
) else if "!RC!"=="10" (
    echo   RESULT: SIMULACION   exit=10   ^(no se ha cambiado nada^)
) else if "!RC!"=="5" (
    echo   RESULT: SIN CAMBIOS   exit=5   ^(cancelado o nada que hacer^)
) else if "!RC!"=="1" (
    echo   RESULT: PARTIAL   exit=1   Revisa los avisos; tras reiniciar se puede relanzar.
) else if "!RC!"=="4" (
    echo   RESULT: ADMIN REQUIRED   exit=4
) else (
    echo   RESULT: FAIL   exit=!RC!   El motivo esta arriba.
)
echo   Informe y acta: %ProgramFiles%\NodeDeploy\Formateo\informes\   ^(guarda el acta fuera del equipo^)
if "!RC!"=="0" echo   Si esta carpeta esta en el escritorio, se borra sola al terminar.
if "!RC!"=="3" echo   Si esta carpeta esta en el escritorio, se borra sola al terminar.
echo ============================================================

REM ---- Si algo fallo: abre el informe en el Bloc de notas (queda en Program Files y en informes\) ----
if "!RC!"=="1" call :OPEN_LOG
if not "!RC!"=="0" if not "!RC!"=="1" if not "!RC!"=="3" if not "!RC!"=="5" if not "!RC!"=="10" if not "!RC!"=="4" call :OPEN_LOG

REM ---- Reinicio: si quedo todo bien (0) o solo falta lo que se borra al arrancar (3) ----
if not "!RC!"=="0" if not "!RC!"=="3" goto :END
if "!NOREBOOT!"=="1" goto :OK_END
echo.
echo [STEP] Reinicio en 15 s. Para cancelarlo: shutdown /a
shutdown /r /t 15 /c "NodeDeploy: formateado. Reinicio en 15 s. Para cancelar: shutdown /a" >nul 2>&1
set "SD_RC=!ERRORLEVEL!"
if "!SD_RC!"=="1190" (
    shutdown /a >nul 2>&1
    shutdown /r /t 15 /c "NodeDeploy: formateado. Reinicio en 15 s. Para cancelar: shutdown /a" >nul 2>&1
    set "SD_RC=!ERRORLEVEL!"
)
if not "!SD_RC!"=="0" (
    echo [WARN] No se pudo programar el reinicio ^(shutdown !SD_RC!^). Reinicia a mano.
    goto :OK_END
)
call :SELF_CLEAN
exit /b 0

:OK_END
echo.
echo Pulsa una tecla para cerrar esta ventana...
pause >nul
call :SELF_CLEAN
exit /b 0

REM ---- Todo bien: si esta carpeta esta en un escritorio de C:, se borra (el usuario nuevo no la ve). ----
REM      En el disco externo no se toca. El informe queda en %ProgramFiles%\NodeDeploy\Formateo\informes\.
:SELF_CLEAN
REM Solo una SUBcarpeta de un escritorio (...\Desktop\Algo); nunca el propio escritorio
set "NODESK=!SCRIPT_DIR:\Desktop\=!"
set "NODESK=!NODESK:\Escritorio\=!"
if "!NODESK!"=="!SCRIPT_DIR!" exit /b 0
if /i not "!SCRIPT_DIR:~0,2!"=="%SystemDrive%" exit /b 0
echo [STEP] Borrando la carpeta del escritorio: !SCRIPT_DIR!
cd /d "%TEMP%"
start "" /min cmd /c "timeout /t 3 /nobreak >nul & rd /s /q "!SCRIPT_DIR!""
exit /b 0

:OPEN_LOG
set "LOGDIR=%ProgramFiles%\NodeDeploy\Formateo\informes"
for /f "delims=" %%F in ('dir /b /o-d "!LOGDIR!\Formateo_*.txt" 2^>nul') do (
    echo   Abriendo el informe: !LOGDIR!\%%F
    start "" notepad.exe "!LOGDIR!\%%F"
    exit /b 0
)
exit /b 0

:END
echo.
echo Pulsa una tecla para cerrar esta ventana...
pause >nul
if "!RC!"=="" set "RC=0"
set "FINAL_RC=!RC!"
endlocal & exit /b %FINAL_RC%