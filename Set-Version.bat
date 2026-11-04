@echo off
setlocal
cd /d "%~dp0"
if "%~1"=="" (
    powershell.exe -ExecutionPolicy Bypass -NoProfile -File "%~dp0Set-PokeDebugVersion.ps1"
) else (
    powershell.exe -ExecutionPolicy Bypass -NoProfile -File "%~dp0Set-PokeDebugVersion.ps1" -NewVersion "%~1"
)
pause
