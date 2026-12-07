@echo off
setlocal
where pwsh.exe >nul 2>&1
if not errorlevel 1 (
    pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0AIAgentScanner.ps1" -CreateShortcut
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0AIAgentScanner.ps1" -CreateShortcut
)
if errorlevel 1 (
    echo.
    echo   Failed to create shortcut.
    pause
    exit /b 1
)
echo.
echo   Shortcut "AI Agent 检测器.lnk" is ready in this folder.
exit /b 0
