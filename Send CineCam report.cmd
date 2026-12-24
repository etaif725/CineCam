@echo off
rem Double-click after you saved a bug report in the CineCam Debug menu.
rem Nothing is sent unless you agree on the next screen.
setlocal
cscript //nologo "%~dp0send_report.js" %*
echo.
pause
