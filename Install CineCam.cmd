@echo off
rem Double-click installer. Pass a scripts folder to install somewhere else:
rem   "Install CineCam.cmd" "D:\VISE\scripts"
setlocal
chcp 65001 >nul
if "%~1"=="" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -Target "%~1"
)
echo.
pause
