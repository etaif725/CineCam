@echo off
setlocal
start "" wscript //nologo "%~dp0install_launch.vbs" -Uninstall %*
exit /b 0
