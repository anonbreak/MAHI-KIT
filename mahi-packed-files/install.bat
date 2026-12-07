@echo off
setlocal
set "KIT=%~dp0.."
powershell -NoProfile -ExecutionPolicy Bypass -File "%KIT%\lib\install.ps1" %*
set "RC=%ERRORLEVEL%"
echo.
if "%RC%"=="0" (echo install: OK) else (echo install: FAILED %RC%)
pause
exit /b %RC%
