@echo off
rem Double-click installer. Pass a scripts folder to install somewhere else:
rem   "Install CineCam.cmd" "D:\VISE\scripts"
setlocal
start "" wscript //nologo "%~dp0install_launch.vbs" %*
exit /b 0
