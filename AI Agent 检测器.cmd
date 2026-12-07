@echo off
setlocal
set "PS1=%~dp0AIAgentScanner.ps1"

if not exist "%PS1%" (
    echo.
    echo   AIAgentScanner.ps1 not found next to this launcher.
    echo.
    pause
    exit /b 1
)

where pwsh.exe >nul 2>&1
if not errorlevel 1 (
    start "" pwsh.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%PS1%"
    exit /b 0
)

start "" powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%PS1%"
exit /b 0
